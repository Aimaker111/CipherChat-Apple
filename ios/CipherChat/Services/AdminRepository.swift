import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class AdminRepository {
    private lazy var db = FirestoreProvider.db
    private lazy var auth = Auth.auth()

    private struct CachedEmail {
        let value: String?
        let fetchedAt: Date
    }
    private var emailCache: [String: CachedEmail] = [:]
    private let cacheTTL: TimeInterval = 300 // 5 minutes

    private func requireAdminUid() throws -> String {
        guard let user = auth.currentUser, AppConfig.isAdminUser(user) else {
            throw NSError(
                domain: "CipherChatAdmin",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Admin access is restricted to verified \(AppConfig.adminEmail)."]
            )
        }
        return user.uid
    }

    func listenOwnBanStatus(uid: String, onChange: @escaping (BannedUser?) -> Void) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.bannedUsers).document(uid).addSnapshotListener { snap, error in
            Task { @MainActor in
                if error != nil {
                    // Fail safe: do not kick on transient offline error during session check.
                    return
                }
                guard let snap, snap.exists else {
                    onChange(nil)
                    return
                }
                onChange(try? snap.data(as: BannedUser.self))
            }
        }
    }

    func listenAllUsersAndBans(
        onChange: @escaping (LoadState<[AdminUserRow]>) -> Void
    ) -> [ListenerRegistration] {
        guard let adminUid = try? requireAdminUid() else {
            onChange(.failed("Admin access is restricted to verified \(AppConfig.adminEmail)."))
            return []
        }

        var latestUsers: [UserProfile] = []
        var latestBans: [BannedUser] = []
        var hasUsers = false
        var hasBans = false
        var usersError: String?
        var bansError: String?

        func mergeAndEmit() {
            if let err = usersError ?? bansError {
                onChange(.failed(err))
                return
            }
            guard hasUsers && hasBans else {
                onChange(.loading)
                return
            }

            let banByUid = Dictionary(uniqueKeysWithValues: latestBans.compactMap { b -> (String, BannedUser)? in
                guard let uid = b.resolvedUid else { return nil }
                return (uid, b)
            })
            let userByUid = Dictionary(uniqueKeysWithValues: latestUsers.compactMap { u -> (String, UserProfile)? in
                guard let uid = u.resolvedId else { return nil }
                return (uid, u)
            })

            var rows: [AdminUserRow] = latestUsers.compactMap { profile in
                guard let uid = profile.resolvedId else { return nil }
                return AdminUserRow(
                    profile: profile,
                    email: emailCache[uid]?.value,
                    banRecord: banByUid[uid],
                    isSelfAdmin: uid == adminUid
                )
            }

            for ban in latestBans {
                guard let uid = ban.resolvedUid, userByUid[uid] == nil else { continue }
                let placeholder = UserProfile(
                    id: uid,
                    uid: uid,
                    displayName: ban.displayName.isEmpty ? "Deleted User" : ban.displayName,
                    verified: false
                )
                rows.append(AdminUserRow(profile: placeholder, email: emailCache[uid]?.value, banRecord: ban, isSelfAdmin: false))
            }

            rows.sort { a, b in
                if a.isSelfAdmin != b.isSelfAdmin { return a.isSelfAdmin }
                if a.isBanned != b.isBanned { return a.isBanned }
                return a.profile.displayName.localizedCaseInsensitiveCompare(b.profile.displayName) == .orderedAscending
            }
            onChange(.loaded(rows))
        }

        let uReg = db.collection(FirestoreSchema.Collections.users).addSnapshotListener { snap, error in
            Task { @MainActor in
                if let error {
                    usersError = FirestoreSchema.userReadableError(error)
                } else {
                    usersError = nil
                    hasUsers = true
                    latestUsers = (snap?.documents ?? []).compactMap { doc in
                        guard var u = try? doc.data(as: UserProfile.self) else { return nil }
                        if u.uid.isEmpty { u.uid = doc.documentID }
                        return u
                    }
                }
                mergeAndEmit()
            }
        }

        let bReg = db.collection(FirestoreSchema.Collections.bannedUsers).addSnapshotListener { snap, error in
            Task { @MainActor in
                if let error {
                    bansError = FirestoreSchema.userReadableError(error)
                } else {
                    bansError = nil
                    hasBans = true
                    latestBans = (snap?.documents ?? []).compactMap { doc in
                        guard var b = try? doc.data(as: BannedUser.self) else { return nil }
                        if b.uid.isEmpty { b.uid = doc.documentID }
                        return b
                    }
                }
                mergeAndEmit()
            }
        }

        return [uReg, bReg]
    }

    /// Cached on-demand email lookup to avoid refetching private docs on every listener emit.
    func fetchUserEmail(uid: String, forceRefresh: Bool = false) async -> String? {
        guard (try? requireAdminUid()) != nil, !uid.isEmpty else { return nil }
        if !forceRefresh, let cached = emailCache[uid], Date().timeIntervalSince(cached.fetchedAt) < cacheTTL {
            return cached.value
        }
        do {
            let snap = try await db.collection(FirestoreSchema.Collections.users)
                .document(uid)
                .collection(FirestoreSchema.Collections.privateInfo)
                .document(FirestoreSchema.Docs.privateInfo)
                .getDocument()
            let email = snap.get(FirestoreSchema.Fields.email) as? String
            emailCache[uid] = CachedEmail(value: email, fetchedAt: Date())
            return email
        } catch {
            emailCache[uid] = CachedEmail(value: nil, fetchedAt: Date())
            return nil
        }
    }

    func banUser(target: UserProfile, reason: String) async throws {
        let adminUid = try requireAdminUid()
        guard let uid = target.resolvedId, !uid.isEmpty else {
            throw NSError(domain: "CipherChatAdmin", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid user ID."])
        }
        guard !AppConfig.isSelfAdminTarget(adminUid: adminUid, targetUid: uid) else {
            throw NSError(domain: "CipherChatAdmin", code: 403, userInfo: [NSLocalizedDescriptionKey: "You cannot ban your own admin account."])
        }

        var payload: [String: Any] = [
            FirestoreSchema.Fields.uid: uid,
            FirestoreSchema.Fields.displayName: String((target.displayName.isEmpty ? "CipherChat User" : target.displayName).prefix(FirestoreSchema.Limits.maxDisplayName)),
            FirestoreSchema.Fields.bannedByEmail: AppConfig.adminEmail,
            FirestoreSchema.Fields.bannedAt: FieldValue.serverTimestamp()
        ]
        let safeReason = String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FirestoreSchema.Limits.maxReasonLength))
        if !safeReason.isEmpty { payload[FirestoreSchema.Fields.reason] = safeReason }

        let batch = db.batch()
        batch.setData(payload, forDocument: db.collection(FirestoreSchema.Collections.bannedUsers).document(uid))

        let userRef = db.collection(FirestoreSchema.Collections.users).document(uid)
        if let snap = try? await userRef.getDocument(), snap.exists {
            batch.updateData([
                FirestoreSchema.Fields.verified: false,
                FirestoreSchema.Fields.isOnline: false,
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ], forDocument: userRef)
        }
        appendAuditLog(to: batch, action: "BAN", targetUid: uid, adminUid: adminUid, reason: safeReason)
        try await batch.commit()
    }

    func unbanUser(targetUid: String) async throws {
        let adminUid = try requireAdminUid()
        guard !targetUid.isEmpty else {
            throw NSError(domain: "CipherChatAdmin", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid user ID."])
        }
        let batch = db.batch()
        batch.deleteDocument(db.collection(FirestoreSchema.Collections.bannedUsers).document(targetUid))
        let userRef = db.collection(FirestoreSchema.Collections.users).document(targetUid)
        if let snap = try? await userRef.getDocument(), snap.exists {
            batch.updateData([
                FirestoreSchema.Fields.verified: true,
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ], forDocument: userRef)
        }
        appendAuditLog(to: batch, action: "UNBAN", targetUid: targetUid, adminUid: adminUid, reason: "")
        try await batch.commit()
    }

    /// Deletes the user's Firestore profile & private email doc (and optionally bans their UID).
    /// NOTE: Historical messages, groups, and the Firebase Auth login itself are NOT deleted client-side.
    func deleteUser(target: UserProfile, alsoBan: Bool, reason: String) async throws {
        let adminUid = try requireAdminUid()
        guard let uid = target.resolvedId, !uid.isEmpty else {
            throw NSError(domain: "CipherChatAdmin", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid user ID."])
        }
        guard !AppConfig.isSelfAdminTarget(adminUid: adminUid, targetUid: uid) else {
            throw NSError(domain: "CipherChatAdmin", code: 403, userInfo: [NSLocalizedDescriptionKey: "You cannot delete your own admin account."])
        }

        let safeReason = String((reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Deleted profile by admin" : reason).prefix(FirestoreSchema.Limits.maxReasonLength))
        let batch = db.batch()
        batch.deleteDocument(
            db.collection(FirestoreSchema.Collections.users)
                .document(uid)
                .collection(FirestoreSchema.Collections.privateInfo)
                .document(FirestoreSchema.Docs.privateInfo)
        )
        batch.deleteDocument(db.collection(FirestoreSchema.Collections.users).document(uid))

        if alsoBan {
            batch.setData([
                FirestoreSchema.Fields.uid: uid,
                FirestoreSchema.Fields.displayName: String((target.displayName.isEmpty ? "Deleted User" : target.displayName).prefix(FirestoreSchema.Limits.maxDisplayName)),
                FirestoreSchema.Fields.reason: safeReason,
                FirestoreSchema.Fields.bannedByEmail: AppConfig.adminEmail,
                FirestoreSchema.Fields.bannedAt: FieldValue.serverTimestamp()
            ], forDocument: db.collection(FirestoreSchema.Collections.bannedUsers).document(uid))
        }
        appendAuditLog(to: batch, action: alsoBan ? "DELETE_AND_BAN" : "DELETE_PROFILE", targetUid: uid, adminUid: adminUid, reason: safeReason)
        try await batch.commit()
        emailCache.removeValue(forKey: uid)
    }

    private func appendAuditLog(to batch: WriteBatch, action: String, targetUid: String, adminUid: String, reason: String) {
        let ref = db.collection(FirestoreSchema.Collections.adminAuditLogs).document()
        var entry: [String: Any] = [
            FirestoreSchema.Fields.action: action,
            FirestoreSchema.Fields.targetUid: targetUid,
            FirestoreSchema.Fields.adminUid: adminUid,
            FirestoreSchema.Fields.adminEmail: AppConfig.adminEmail,
            FirestoreSchema.Fields.timestamp: FieldValue.serverTimestamp()
        ]
        if !reason.isEmpty {
            entry[FirestoreSchema.Fields.reason] = reason
        }
        batch.setData(entry, forDocument: ref)
    }
}

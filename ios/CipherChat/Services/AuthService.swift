import Foundation
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import GoogleSignIn

enum FirestoreProvider {
    static var db: Firestore {
        precondition(AppConfig.isValidNamedDatabaseId(), "Invalid Firestore named database ID in AppConfig.")
        return Firestore.firestore(database: AppConfig.firestoreDatabaseId)
    }
}

@MainActor
final class AuthService {
    private lazy var auth: Auth = Auth.auth()
    private lazy var db: Firestore = FirestoreProvider.db

    var currentUser: User? { auth.currentUser }

    func signInWithGoogle() async throws -> User {
        guard let clientID = FirebaseApp.app()?.options.clientID,
              !clientID.isEmpty,
              !clientID.contains("REPLACE_WITH") else {
            throw NSError(
                domain: "CipherChatAuth",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Google Sign-In is not configured. Add your real GoogleService-Info.plist."]
            )
        }
        let expectedScheme = clientID.split(separator: ".").reversed().joined(separator: ".").lowercased()
        let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }.map { $0.lowercased() }
        guard schemes.contains(expectedScheme) else {
            throw NSError(domain: "CipherChatAuth", code: -4, userInfo: [
                NSLocalizedDescriptionKey: "Google Sign-In is missing its callback URL scheme. Check the app's Info.plist configuration."
            ])
        }
        let serverClientID = (Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist")
            .flatMap { NSDictionary(contentsOf: $0) }?["GIDServerClientID"] as? String)
        let result = try await PlatformAuthPresenter.signInWithGoogle(clientID: clientID, serverClientID: serverClientID)
        guard let idToken = result.user.idToken?.tokenString else {
            throw NSError(
                domain: "CipherChatAuth",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "Google Sign-In did not return a valid token."]
            )
        }

        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        let authResult = try await auth.signIn(with: credential)
        return authResult.user
    }

    /// Checks server-side ban status FIRST, initializes Keychain key safely,
    /// and signs out cleanly if any step fails so Auth never stays stale.
    func ensureUserProfileAndKeys(for user: User) async throws -> UserProfile {
        let uid = user.uid
        let userRef = db.collection(FirestoreSchema.Collections.users).document(uid)
        let privateRef = userRef.collection(FirestoreSchema.Collections.privateInfo).document(FirestoreSchema.Docs.privateInfo)
        do {
            async let banRead = db.collection(FirestoreSchema.Collections.bannedUsers).document(uid).getDocument()
            async let profileRead = userRef.getDocument()
            async let privateRead = privateRef.getDocument()
            let banSnap = try await banRead
            if banSnap.exists {
                let reason = (try? banSnap.data(as: BannedUser.self))?.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let suffix = reason.isEmpty ? "" : "\n\nReason: \(reason)"
                throw NSError(domain: "CipherChatBan", code: 403, userInfo: [
                    NSLocalizedDescriptionKey: "Your account has been suspended by an administrator.\(suffix)"
                ])
            }
            let (existing, privateSnap) = try await (profileRead, privateRead)
            let publicKey = try CryptoService.shared.getOrCreatePublicKeyBase64(uid: uid)
            let rawName = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = String((rawName.isEmpty ? "CipherChat User" : rawName).prefix(FirestoreSchema.Limits.maxDisplayName))
            let email = user.email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if existing.exists,
               var profile = try? existing.data(as: UserProfile.self),
               profile.verified, profile.publicKeyBase64 == publicKey,
               (email.isEmpty || (privateSnap.get(FirestoreSchema.Fields.email) as? String) == email),
               (email.isEmpty || profile.emailHash == CryptoService.emailSHA256(email)) {
                if profile.uid.isEmpty { profile.uid = uid }
                Task { await self.setOnline(true, uid: uid) }
                return profile
            }
            var profileData: [String: Any] = [
                FirestoreSchema.Fields.verified: true,
                FirestoreSchema.Fields.isOnline: true,
                FirestoreSchema.Fields.lastSeenAt: FieldValue.serverTimestamp(),
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp(),
                FirestoreSchema.Fields.publicKeyBase64: publicKey
            ]
            if !email.isEmpty { profileData[FirestoreSchema.Fields.emailHash] = CryptoService.emailSHA256(email) }
            if !existing.exists {
                profileData[FirestoreSchema.Fields.uid] = uid
                profileData[FirestoreSchema.Fields.displayName] = name
                profileData[FirestoreSchema.Fields.createdAt] = FieldValue.serverTimestamp()
                if let photo = user.photoURL?.absoluteString, photo.count <= FirestoreSchema.Limits.maxPhotoUrlLength {
                    profileData[FirestoreSchema.Fields.photoUrl] = photo
                }
            }
            // A single batch avoids serial network round trips while preserving existing fields.
            let batch = db.batch()
            batch.setData(profileData, forDocument: userRef, merge: true)
            if !email.isEmpty {
                var privateData: [String: Any] = [
                    FirestoreSchema.Fields.uid: uid,
                    FirestoreSchema.Fields.email: email,
                    FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
                ]
                if !privateSnap.exists { privateData[FirestoreSchema.Fields.createdAt] = FieldValue.serverTimestamp() }
                batch.setData(privateData, forDocument: privateRef, merge: true)
            }
            try await batch.commit()
            var profile = (try? existing.data(as: UserProfile.self)) ?? UserProfile(id: uid, uid: uid, displayName: name)
            if profile.uid.isEmpty { profile.uid = uid }
            profile.publicKeyBase64 = publicKey
            profile.verified = true
            profile.isOnline = true
            return profile
        } catch {
            try? signOut()
            throw error
        }
    }

    func updateProfile(uid: String, displayName: String, bio: String) async throws {
        guard !uid.isEmpty, auth.currentUser?.uid == uid else {
            throw NSError(domain: "CipherChatAuth", code: 401, userInfo: [NSLocalizedDescriptionKey: "Please sign in again to edit your profile."])
        }
        let safeName = String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FirestoreSchema.Limits.maxDisplayName))
        guard !safeName.isEmpty else {
            throw NSError(domain: "CipherChatAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Display name cannot be empty."])
        }
        let safeBio = String(bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FirestoreSchema.Limits.maxBio))
        try await db.collection(FirestoreSchema.Collections.users).document(uid).updateData([
            FirestoreSchema.Fields.displayName: safeName,
            FirestoreSchema.Fields.bio: safeBio,
            FirestoreSchema.Fields.verified: true,
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ])
    }

    /// Marks the user offline BEFORE sign-out invalidates the Firebase Auth session.
    func setOnline(_ isOnline: Bool, uid: String) async {
        guard !uid.isEmpty, auth.currentUser?.uid == uid else { return }
        do {
            try await db.collection(FirestoreSchema.Collections.users).document(uid).updateData([
                FirestoreSchema.Fields.isOnline: isOnline,
                FirestoreSchema.Fields.lastSeenAt: FieldValue.serverTimestamp(),
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ])
        } catch {
            // Presence update is best-effort when offline.
        }
    }

    func signOut() throws {
        CryptoService.shared.clearCachedKeys()
        GIDSignIn.sharedInstance.signOut()
        try auth.signOut()
    }
}


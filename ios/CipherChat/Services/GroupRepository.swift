import Foundation
import FirebaseFirestore

@MainActor
final class GroupRepository {
    private lazy var db = FirestoreProvider.db
    private let crypto: CryptoService

    init(crypto: CryptoService = .shared) {
        self.crypto = crypto
    }

    func listenCommunities(
        for myUid: String,
        onChange: @escaping (LoadState<[Community]>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.communities)
            .whereField(FirestoreSchema.Fields.memberUids, arrayContains: myUid)
            .addSnapshotListener { snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Communities unavailable."))
                        return
                    }
                    let list = snap.documents
                        .compactMap { doc -> Community? in
                            guard let c = try? doc.data(as: Community.self), c.resolvedId != nil else { return nil }
                            return c
                        }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                    onChange(.loaded(list))
                }
            }
    }

    func listenGroups(
        for myUid: String,
        onChange: @escaping (LoadState<[GroupChat]>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.groups)
            .whereField(FirestoreSchema.Fields.memberUids, arrayContains: myUid)
            .addSnapshotListener { snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Groups unavailable."))
                        return
                    }
                    let list = snap.documents
                        .compactMap { doc -> GroupChat? in
                            guard let g = try? doc.data(as: GroupChat.self), g.resolvedId != nil else { return nil }
                            return g
                        }
                        .sorted {
                            ($0.lastMessageAt?.dateValue() ?? $0.createdAt?.dateValue() ?? .distantPast) >
                            ($1.lastMessageAt?.dateValue() ?? $1.createdAt?.dateValue() ?? .distantPast)
                        }
                    onChange(.loaded(list))
                }
            }
    }

    func createCommunity(name: String, description: String, creatorUid: String, memberUids: [String]) async throws {
        let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty, safeName.count <= FirestoreSchema.Limits.maxGroupName else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Community name must be 1–\(FirestoreSchema.Limits.maxGroupName) characters."])
        }
        let safeDesc = String(description.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FirestoreSchema.Limits.maxGroupDescription))
        let allMembers = Array(Set([creatorUid] + memberUids))
        guard allMembers.count <= FirestoreSchema.Limits.maxGroupMembers else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Maximum \(FirestoreSchema.Limits.maxGroupMembers) members per community."])
        }

        let communityRef = db.collection(FirestoreSchema.Collections.communities).document()
        let updatesRef = db.collection(FirestoreSchema.Collections.groups).document()

        // Atomic batch creates both the community and its linked admin-only updates channel.
        let batch = db.batch()
        batch.setData([
            FirestoreSchema.Fields.name: "\(safeName) Updates",
            FirestoreSchema.Fields.description: "Announcements for \(safeName)",
            FirestoreSchema.Fields.creatorId: creatorUid,
            FirestoreSchema.Fields.memberUids: allMembers,
            FirestoreSchema.Fields.adminUids: [creatorUid],
            FirestoreSchema.Fields.communityId: communityRef.documentID,
            FirestoreSchema.Fields.updatesChannel: true,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ], forDocument: updatesRef)

        batch.setData([
            FirestoreSchema.Fields.name: safeName,
            FirestoreSchema.Fields.description: safeDesc,
            FirestoreSchema.Fields.creatorId: creatorUid,
            FirestoreSchema.Fields.memberUids: allMembers,
            FirestoreSchema.Fields.adminUids: [creatorUid],
            FirestoreSchema.Fields.updatesGroupId: updatesRef.documentID,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ], forDocument: communityRef)

        try await batch.commit()
    }

    func createGroup(name: String, description: String, creatorUid: String, memberUids: [String], communityId: String? = nil) async throws {
        let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty, safeName.count <= FirestoreSchema.Limits.maxGroupName else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Group name must be 1–\(FirestoreSchema.Limits.maxGroupName) characters."])
        }
        let safeDesc = String(description.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FirestoreSchema.Limits.maxGroupDescription))
        let allMembers = Array(Set([creatorUid] + memberUids))
        guard allMembers.count <= FirestoreSchema.Limits.maxGroupMembers else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Maximum \(FirestoreSchema.Limits.maxGroupMembers) members per group."])
        }

        var payload: [String: Any] = [
            FirestoreSchema.Fields.name: safeName,
            FirestoreSchema.Fields.description: safeDesc,
            FirestoreSchema.Fields.creatorId: creatorUid,
            FirestoreSchema.Fields.memberUids: allMembers,
            FirestoreSchema.Fields.adminUids: [creatorUid],
            FirestoreSchema.Fields.updatesChannel: false,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ]
        if let communityId, !communityId.isEmpty {
            payload[FirestoreSchema.Fields.communityId] = communityId
        }
        try await db.collection(FirestoreSchema.Collections.groups).document().setData(payload)
    }

    func listenGroupMessages(
        groupId: String,
        myUid: String,
        onChange: @escaping (LoadState<[DecryptedChatMessage]>) -> Void
    ) -> ListenerRegistration {
        var decryptedCache: [String: (GroupEncryptedMessage, DecryptedChatMessage)] = [:]
        return db.collection(FirestoreSchema.Collections.groups)
            .document(groupId)
            .collection(FirestoreSchema.Collections.messages)
            .order(by: FirestoreSchema.Fields.createdAt, descending: false)
            .addSnapshotListener { [crypto] snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Group messages unavailable."))
                        return
                    }
                    let list: [DecryptedChatMessage] = snap.documents.compactMap { doc in
                        guard let msg = try? doc.data(as: GroupEncryptedMessage.self) else {
                            return nil
                        }
                        if let cached = decryptedCache[doc.documentID], cached.0 == msg { return cached.1 }
                        let decode: () -> DecryptedChatMessage? = {
                        if msg.deletedForUids?.contains(myUid) == true { return nil }
                        let isOutgoing = msg.senderId == myUid
                        let msgType = msg.parsedMessageType

                        if msg.deletedForEveryone == true || msgType == .deleted {
                            return DecryptedChatMessage(
                                id: doc.documentID,
                                senderId: msg.senderId,
                                senderName: isOutgoing ? "You" : msg.senderName,
                                text: "This message was deleted",
                                messageType: .deleted,
                                createdAt: msg.createdAt?.dateValue(),
                                isOutgoing: isOutgoing,
                                deletedForEveryone: true
                            )
                        }

                        // Do NOT silently drop messages missing a ciphertext for the current user.
                        guard let envelope = msg.ciphertextsByUid[myUid] else {
                            return DecryptedChatMessage(
                                id: doc.documentID,
                                senderId: msg.senderId,
                                senderName: isOutgoing ? "You" : msg.senderName,
                                text: DecryptionFailureReason.missingKey.userMessage,
                                messageType: msgType,
                                createdAt: msg.createdAt?.dateValue(),
                                isOutgoing: isOutgoing,
                                decryptionFailure: .missingKey
                            )
                        }

                        let ctx = EncryptionContext(
                            conversationId: groupId,
                            messageId: doc.documentID,
                            senderUid: msg.senderId,
                            recipientOrGroupId: groupId,
                            messageType: msgType
                        )
                        do {
                            let json = try crypto.decryptGroupEnvelope(envelopeString: envelope, myUid: myUid, context: ctx)
                            let payload = DecryptedPayload.fromJSONString(json)
                            return DecryptedChatMessage(
                                id: doc.documentID,
                                senderId: msg.senderId,
                                senderName: isOutgoing ? "You" : msg.senderName,
                                text: payload?.text ?? json,
                                messageType: MessageType(rawValue: payload?.type ?? "") ?? msgType,
                                createdAt: msg.createdAt?.dateValue(),
                                isOutgoing: isOutgoing
                            )
                        } catch let cryptoError as CryptoError {
                            return DecryptedChatMessage(
                                id: doc.documentID,
                                senderId: msg.senderId,
                                senderName: isOutgoing ? "You" : msg.senderName,
                                text: cryptoError.failureReason.userMessage,
                                messageType: msgType,
                                createdAt: msg.createdAt?.dateValue(),
                                isOutgoing: isOutgoing,
                                decryptionFailure: cryptoError.failureReason
                            )
                        } catch {
                            return DecryptedChatMessage(
                                id: doc.documentID,
                                senderId: msg.senderId,
                                senderName: isOutgoing ? "You" : msg.senderName,
                                text: DecryptionFailureReason.corruptedCiphertext.userMessage,
                                messageType: msgType,
                                createdAt: msg.createdAt?.dateValue(),
                                isOutgoing: isOutgoing,
                                decryptionFailure: .corruptedCiphertext
                            )
                        }
                        }
                        let result = decode()
                        if let result, result.decryptionFailure == nil { decryptedCache[doc.documentID] = (msg, result) }
                        else { decryptedCache.removeValue(forKey: doc.documentID) }
                        return result
                    }
                    let liveIds = Set(snap.documents.map(\.documentID))
                    decryptedCache = decryptedCache.filter { liveIds.contains($0.key) }
                    onChange(.loaded(list))
                }
            }
    }

    /// Verifies group existence, current membership, admin status (for announcements),
    /// and valid public keys for EVERY current member before writing an encrypted group envelope.
    func sendGroupMessage(group: GroupChat, sender: UserProfile, membersByUid: [String: UserProfile], text: String) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Message cannot be empty."])
        }
        guard let groupId = group.resolvedId, let senderUid = sender.resolvedId else {
            throw NSError(domain: "CipherChatGroup", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid group or sender ID."])
        }

        let groupRef = db.collection(FirestoreSchema.Collections.groups).document(groupId)
        let freshSnap = try await groupRef.getDocument()
        guard freshSnap.exists, let freshGroup = try? freshSnap.data(as: GroupChat.self) else {
            throw NSError(domain: "CipherChatGroup", code: 404, userInfo: [NSLocalizedDescriptionKey: "This group no longer exists."])
        }
        guard freshGroup.memberUids.contains(senderUid) else {
            throw NSError(domain: "CipherChatGroup", code: 403, userInfo: [NSLocalizedDescriptionKey: "You are no longer a member of this group."])
        }
        if freshGroup.updatesChannel && !freshGroup.adminUids.contains(senderUid) {
            throw NSError(domain: "CipherChatGroup", code: 403, userInfo: [NSLocalizedDescriptionKey: "Only community admins can post in this announcement channel."])
        }

        // Gather & verify public keys for EVERY member (never silently skip anyone).
        var keysByUid: [String: String] = [:]
        var missingMembers: [String] = []
        let myPubKey = try crypto.getOrCreatePublicKeyBase64(uid: senderUid)

        for uid in freshGroup.memberUids {
            if uid == senderUid {
                keysByUid[uid] = myPubKey
                continue
            }
            let cachedKey = membersByUid[uid]?.publicKeyBase64
            let resolvedKey: String
            let label = membersByUid[uid]?.displayName ?? String(uid.prefix(10))
            if let cachedKey, !cachedKey.isEmpty {
                resolvedKey = cachedKey
            } else {
                let snap = try? await db.collection(FirestoreSchema.Collections.users).document(uid).getDocument()
                resolvedKey = (snap?.get(FirestoreSchema.Fields.publicKeyBase64) as? String) ?? ""
            }
            do {
                _ = try CryptoService.validatePublicKey(resolvedKey)
                keysByUid[uid] = resolvedKey
            } catch {
                missingMembers.append(label)
            }
        }

        guard missingMembers.isEmpty else {
            let names = missingMembers.prefix(3).joined(separator: ", ")
            throw NSError(
                domain: "CipherChatGroup",
                code: 412,
                userInfo: [NSLocalizedDescriptionKey: "Cannot send: missing or incompatible encryption key for \(names)."]
            )
        }

        let msgRef = groupRef.collection(FirestoreSchema.Collections.messages).document()
        let payload = DecryptedPayload(type: MessageType.text.rawValue, text: trimmed)
        let json = try payload.toJSONString()
        let ctx = EncryptionContext(
            conversationId: groupId,
            messageId: msgRef.documentID,
            senderUid: senderUid,
            recipientOrGroupId: groupId,
            messageType: .text
        )

        let envelopes = try crypto.encryptGroupEnvelope(
            plaintext: json,
            memberUids: freshGroup.memberUids,
            publicKeysByUid: keysByUid,
            context: ctx
        )

        let batch = db.batch()
        batch.setData([
            FirestoreSchema.Fields.groupId: groupId,
            FirestoreSchema.Fields.senderId: senderUid,
            FirestoreSchema.Fields.senderName: String(sender.displayName.prefix(FirestoreSchema.Limits.maxDisplayName)),
            FirestoreSchema.Fields.memberUids: freshGroup.memberUids,
            FirestoreSchema.Fields.ciphertextsByUid: envelopes,
            FirestoreSchema.Fields.messageType: MessageType.text.rawValue,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp()
        ], forDocument: msgRef)

        batch.updateData([
            FirestoreSchema.Fields.lastSenderId: senderUid,
            FirestoreSchema.Fields.lastSenderName: String(sender.displayName.prefix(FirestoreSchema.Limits.maxDisplayName)),
            FirestoreSchema.Fields.lastCiphertextsByUid: envelopes,
            FirestoreSchema.Fields.lastMessageType: MessageType.text.rawValue,
            FirestoreSchema.Fields.lastMessageAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ], forDocument: groupRef)

        try await batch.commit()
    }
}

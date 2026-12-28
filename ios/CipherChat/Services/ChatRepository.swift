import Foundation
import OSLog
import FirebaseFirestore

@MainActor
final class ChatRepository {
    private static let messageLog = Logger(subsystem: "com.aistudio.cipherchat", category: "Messages")
    private lazy var db = FirestoreProvider.db
    private let crypto: CryptoService

    init(crypto: CryptoService = .shared) {
        self.crypto = crypto
    }

    nonisolated static func deterministicChatId(_ uidA: String, _ uidB: String) -> String {
        let sorted = [uidA, uidB].sorted()
        return "\(sorted[0])_\(sorted[1])"
    }

    func listenVerifiedDirectory(
        excludingUid myUid: String,
        onChange: @escaping (LoadState<[UserProfile]>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.users)
            .whereField(FirestoreSchema.Fields.verified, isEqualTo: true)
            .addSnapshotListener { snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Directory unavailable."))
                        return
                    }
                    var users: [UserProfile] = []
                    for doc in snap.documents {
                        if var profile = try? doc.data(as: UserProfile.self) {
                            if profile.uid.isEmpty { profile.uid = doc.documentID }
                            if profile.safeId != myUid {
                                users.append(profile)
                            }
                        }
                    }
                    users.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
                    onChange(.loaded(users))
                }
            }
    }

    func listenChats(
        for myUid: String,
        onChange: @escaping (LoadState<[ChatThread]>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.chats)
            .whereField(FirestoreSchema.Fields.participantUids, arrayContains: myUid)
            .addSnapshotListener { snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Chats unavailable."))
                        return
                    }
                    var threads: [ChatThread] = []
                    for doc in snap.documents {
                        if let thread = try? doc.data(as: ChatThread.self), thread.resolvedId != nil {
                            threads.append(thread)
                        }
                    }
                    threads.sort {
                        ($0.lastMessageAt?.dateValue() ?? .distantPast) > ($1.lastMessageAt?.dateValue() ?? .distantPast)
                    }
                    onChange(.loaded(threads))
                }
            }
    }

    func listenChatThread(
        chatId: String,
        onChange: @escaping (LoadState<ChatThread?>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.chats).document(chatId)
            .addSnapshotListener { snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap, snap.exists else {
                        onChange(.loaded(nil))
                        return
                    }
                    onChange(.loaded(try? snap.data(as: ChatThread.self)))
                }
            }
    }

    func listenMessages(
        chatId: String,
        myUid: String,
        peerName: String,
        peerUid: String,
        pinnedMessageId: String? = nil,
        onChange: @escaping (LoadState<[DecryptedChatMessage]>) -> Void
    ) -> ListenerRegistration {
        var decryptedCache: [String: (EncryptedMessage, DecryptedChatMessage)] = [:]
        var processingTask: Task<[(String, EncryptedMessage, DecryptedChatMessage)], Never>?
        return db.collection(FirestoreSchema.Collections.chats)
            .document(chatId)
            .collection(FirestoreSchema.Collections.messages)
            // Ordering on the server excludes documents without createdAt.
            .addSnapshotListener(includeMetadataChanges: true) { [crypto] snap, error in
                Task { @MainActor in
                    if let error {
                        let nsError = error as NSError
                        Self.messageLog.error("Message listener failed: \(nsError.domain, privacy: .public) code \(nsError.code)")
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Messages unavailable."))
                        return
                    }
                    processingTask?.cancel()
                    Self.messageLog.info("Message snapshot: \(snap.documents.count) documents, cached=\(snap.metadata.isFromCache)")
                    if snap.documents.isEmpty && snap.metadata.isFromCache {
                        onChange(.failed("No messages are cached here yet. Waiting for the server…"))
                        return
                    }
                    let messages = snap.documents.map { doc in
                        (doc.documentID, Self.readMessage(data: doc.data(), chatId: chatId,
                                                         myUid: myUid, peerUid: peerUid))
                    }.sorted {
                        let a = $0.1.createdAt?.dateValue() ?? .distantFuture
                        let b = $1.1.createdAt?.dateValue() ?? .distantFuture
                        return a == b ? $0.0 < $1.0 : a < b
                    }
                    let cache = decryptedCache
                    let task = Task.detached(priority: .userInitiated) {
                        var results: [(String, EncryptedMessage, DecryptedChatMessage)] = []
                        for (id, message) in messages {
                            if Task.isCancelled { break }
                            if let cached = cache[id], cached.0 == message {
                                results.append((id, message, cached.1))
                            } else if let decoded = Self.decodeMessage(message, id: id, chatId: chatId,
                                        myUid: myUid, peerName: peerName, pinnedMessageId: pinnedMessageId, crypto: crypto) {
                                results.append((id, message, decoded))
                            }
                        }
                        return results
                    }
                    processingTask = task
                    let results = await task.value
                    guard !task.isCancelled else { return }
                    decryptedCache = [:]
                    for (id, message, decoded) in results where decoded.decryptionFailure == nil {
                        decryptedCache[id] = (message, decoded)
                    }
                    let failures = results.filter { $0.2.decryptionFailure != nil }.count
                    if failures > 0 {
                        Self.messageLog.notice("Messages needing another key or format: \(failures)")
                    }
                    onChange(.loaded(results.map { $0.2 }))
                }
            }
    }

    /// Read optional legacy fields without discarding the entire message.
    nonisolated static func readMessage(data: [String: Any], chatId: String,
                                        myUid: String, peerUid: String) -> EncryptedMessage {
        func string(_ keys: String...) -> String {
            for key in keys {
                if let value = data[key] as? String, !value.isEmpty { return value }
            }
            return ""
        }
        var message = EncryptedMessage()
        message.chatId = string("chatId").isEmpty ? chatId : string("chatId")
        message.senderId = string("senderId", "senderUid")
        message.receiverId = string("receiverId", "receiverUid")
        if message.receiverId.isEmpty, !message.senderId.isEmpty {
            message.receiverId = message.senderId == myUid ? peerUid : myUid
        }
        message.participantUids = data["participantUids"] as? [String] ?? [myUid, peerUid]
        message.ciphertextForSender = string("ciphertextForSender")
        message.ciphertextForReceiver = string("ciphertextForReceiver")
        message.messageType = string("messageType").uppercased()
        if message.messageType.isEmpty { message.messageType = MessageType.text.rawValue }
        message.deletedForUids = data["deletedForUids"] as? [String]
        message.deletedForEveryone = data["deletedForEveryone"] as? Bool
        message.createdAt = data["createdAt"] as? Timestamp
        message.updatedAt = data["updatedAt"] as? Timestamp
        return message
    }

    private nonisolated static func decodeMessage(
        _ msg: EncryptedMessage, id msgId: String, chatId: String, myUid: String,
        peerName: String, pinnedMessageId: String?, crypto: CryptoService
    ) -> DecryptedChatMessage? {
        if msg.deletedForUids?.contains(myUid) == true { return nil }
        guard !msg.senderId.isEmpty, !msg.receiverId.isEmpty else {
            return DecryptedChatMessage(id: msgId, senderId: msg.senderId, senderName: peerName,
                text: "This message has incomplete data.", messageType: .text,
                createdAt: msg.createdAt?.dateValue(), isOutgoing: false,
                decryptionFailure: .corruptedCiphertext)
        }
        let isOutgoing = msg.senderId == myUid
        let msgType = msg.parsedMessageType

        if msg.deletedForEveryone == true || msgType == .deleted {
            return DecryptedChatMessage(
                id: msgId,
                senderId: msg.senderId,
                senderName: isOutgoing ? "You" : peerName,
                text: "This message was deleted",
                messageType: .deleted,
                createdAt: msg.createdAt?.dateValue(),
                isOutgoing: isOutgoing,
                deletedForEveryone: true,
                isPinned: pinnedMessageId == msgId
            )
        }

        let cipher = isOutgoing ? msg.ciphertextForSender : msg.ciphertextForReceiver
        let ctx = EncryptionContext(
            conversationId: chatId,
            messageId: msgId,
            senderUid: msg.senderId,
            recipientOrGroupId: msg.receiverId,
            messageType: msgType
        )
        do {
            let json = try crypto.decrypt(ciphertext: cipher, myUid: myUid, context: ctx)
            let payload = DecryptedPayload.fromJSONString(json)
            return DecryptedChatMessage(
                id: msgId,
                senderId: msg.senderId,
                senderName: isOutgoing ? "You" : peerName,
                text: payload?.text ?? json,
                messageType: MessageType(rawValue: payload?.type ?? "") ?? msgType,
                createdAt: msg.createdAt?.dateValue(),
                isOutgoing: isOutgoing,
                replyToMessageId: payload?.replyToMessageId,
                replyToSenderName: payload?.replyToSenderName,
                replyToText: payload?.replyToText,
                forwarded: payload?.forwarded ?? false,
                isPinned: pinnedMessageId == msgId
            )
        } catch let cryptoError as CryptoError {
            return DecryptedChatMessage(
                id: msgId,
                senderId: msg.senderId,
                senderName: isOutgoing ? "You" : peerName,
                text: cryptoError.failureReason.userMessage,
                messageType: msgType,
                createdAt: msg.createdAt?.dateValue(),
                isOutgoing: isOutgoing,
                isPinned: pinnedMessageId == msgId,
                decryptionFailure: cryptoError.failureReason
            )
        } catch {
            return DecryptedChatMessage(
                id: msgId,
                senderId: msg.senderId,
                senderName: isOutgoing ? "You" : peerName,
                text: DecryptionFailureReason.corruptedCiphertext.userMessage,
                messageType: msgType,
                createdAt: msg.createdAt?.dateValue(),
                isOutgoing: isOutgoing,
                isPinned: pinnedMessageId == msgId,
                decryptionFailure: .corruptedCiphertext
            )
        }
    }

    func previewForThread(_ thread: ChatThread, myUid: String) -> (text: String, failure: DecryptionFailureReason?) {
        let isOutgoing = thread.lastSenderId == myUid
        if thread.parsedLastMessageType == .deleted {
            return ("Message deleted", nil)
        }
        let ct = isOutgoing ? thread.lastCiphertextForSender : thread.lastCiphertextForReceiver
        guard ct.hasPrefix(EncryptionVersion.ccv2.wirePrefix) else {
            return (DecryptionFailureReason.unsupportedVersion.userMessage, .unsupportedVersion)
        }
        // Summaries cannot carry per-messageId AAD cleanly across concurrent writes from Android;
        // surface clear encrypted summary label instead of fake plaintext.
        return (isOutgoing ? "You sent an encrypted message" : "Encrypted message", nil)
    }

    /// Sends a CCV2 direct message with pre-generated messageId bound to canonical AAD
    /// and updates the chat summary inside a Firestore transaction to prevent concurrent overwrites.
    func sendMessage(
        myUid: String,
        peer: UserProfile,
        text: String,
        replyTo: DecryptedChatMessage? = nil,
        chatId existingChatId: String? = nil,
        messageId requestedMessageId: String? = nil
    ) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "CipherChatSend", code: 400, userInfo: [NSLocalizedDescriptionKey: "Message cannot be empty."])
        }
        guard !myUid.isEmpty, let peerUid = peer.resolvedId, !peerUid.isEmpty else {
            throw NSError(domain: "CipherChatSend", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid sender or recipient."])
        }
        guard myUid != peerUid else {
            throw NSError(domain: "CipherChatSend", code: 400, userInfo: [NSLocalizedDescriptionKey: "You cannot send a direct message to yourself."])
        }
        guard peer.verified else {
            throw NSError(domain: "CipherChatSend", code: 403, userInfo: [NSLocalizedDescriptionKey: "This user is no longer active or verified."])
        }

        // Validate recipient key BEFORE encrypting or writing anything.
        _ = try CryptoService.validatePublicKey(peer.publicKeyBase64)
        let myPubKey = try crypto.getOrCreatePublicKeyBase64(uid: myUid)

        let chatId = existingChatId ?? Self.deterministicChatId(myUid, peerUid)
        let chatRef = db.collection(FirestoreSchema.Collections.chats).document(chatId)
        let messagesRef = chatRef.collection(FirestoreSchema.Collections.messages)
        let msgRef = requestedMessageId.map { messagesRef.document($0) } ?? messagesRef.document()
        let messageId = msgRef.documentID

        let payload = DecryptedPayload(
            type: MessageType.text.rawValue,
            text: trimmed,
            replyToMessageId: replyTo?.id,
            replyToSenderName: replyTo?.senderName,
            replyToText: replyTo?.text
        )
        let json = try payload.toJSONString()
        let context = EncryptionContext(
            conversationId: chatId,
            messageId: messageId,
            senderUid: myUid,
            recipientOrGroupId: peerUid,
            messageType: .text
        )

        let ctSender = try crypto.encrypt(plaintext: json, recipientPublicKeyBase64: myPubKey, context: context)
        let ctReceiver = try crypto.encrypt(plaintext: json, recipientPublicKeyBase64: peer.publicKeyBase64, context: context)
        let participants = [myUid, peerUid].sorted()

        let messageData: [String: Any] = [
            FirestoreSchema.Fields.chatId: chatId,
            FirestoreSchema.Fields.senderId: myUid,
            FirestoreSchema.Fields.receiverId: peerUid,
            FirestoreSchema.Fields.participantUids: participants,
            FirestoreSchema.Fields.ciphertextForSender: ctSender,
            FirestoreSchema.Fields.ciphertextForReceiver: ctReceiver,
            FirestoreSchema.Fields.messageType: MessageType.text.rawValue,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp()
        ]

        let summaryUpdates: [String: Any] = [
            FirestoreSchema.Fields.lastSenderId: myUid,
            FirestoreSchema.Fields.lastReceiverId: peerUid,
            FirestoreSchema.Fields.lastCiphertextForSender: ctSender,
            FirestoreSchema.Fields.lastCiphertextForReceiver: ctReceiver,
            FirestoreSchema.Fields.lastMessageType: MessageType.text.rawValue,
            FirestoreSchema.Fields.lastMessageAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ]

        _ = try await db.runTransaction { transaction, errorPointer in
            let chatSnap: DocumentSnapshot
            do {
                chatSnap = try transaction.getDocument(chatRef)
            } catch let fetchError as NSError {
                errorPointer?.pointee = fetchError
                return nil
            }

            if chatSnap.exists {
                let existingParticipants = chatSnap.get(FirestoreSchema.Fields.participantUids) as? [String] ?? []
                guard existingParticipants.contains(myUid), existingParticipants.contains(peerUid) else {
                    errorPointer?.pointee = NSError(
                        domain: "CipherChatSend",
                        code: 403,
                        userInfo: [NSLocalizedDescriptionKey: "You are not a participant in this conversation."]
                    )
                    return nil
                }
                transaction.updateData(summaryUpdates, forDocument: chatRef)
            } else {
                var createData = summaryUpdates
                createData[FirestoreSchema.Fields.participantUids] = participants
                createData[FirestoreSchema.Fields.createdAt] = FieldValue.serverTimestamp()
                transaction.setData(createData, forDocument: chatRef)
            }

            transaction.setData(messageData, forDocument: msgRef)
            return nil
        }
    }

    func deleteForMe(chatId: String, messageId: String, myUid: String) async throws {
        guard !myUid.isEmpty else { throw NSError(domain: "CipherChat", code: 401, userInfo: [NSLocalizedDescriptionKey: "Sign in required."]) }
        try await db.collection(FirestoreSchema.Collections.chats)
            .document(chatId)
            .collection(FirestoreSchema.Collections.messages)
            .document(messageId)
            .updateData([
                FirestoreSchema.Fields.deletedForUids: FieldValue.arrayUnion([myUid]),
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ])
    }

    func deleteForEveryone(chatId: String, messageId: String, senderUid: String, myUid: String) async throws {
        guard !myUid.isEmpty, myUid == senderUid else {
            throw NSError(domain: "CipherChat", code: 403, userInfo: [NSLocalizedDescriptionKey: "Only the sender can delete this message for everyone."])
        }
        let placeholder = Data("deleted-placeholder-0000".utf8).base64EncodedString()
        try await db.collection(FirestoreSchema.Collections.chats)
            .document(chatId)
            .collection(FirestoreSchema.Collections.messages)
            .document(messageId)
            .updateData([
                FirestoreSchema.Fields.deletedForEveryone: true,
                FirestoreSchema.Fields.ciphertextForSender: placeholder,
                FirestoreSchema.Fields.ciphertextForReceiver: placeholder,
                FirestoreSchema.Fields.messageType: MessageType.deleted.rawValue,
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ])
    }

    func pinMessage(chatId: String, messageId: String?, byUid: String) async throws {
        guard !byUid.isEmpty else { throw NSError(domain: "CipherChat", code: 401, userInfo: [NSLocalizedDescriptionKey: "Sign in required."]) }
        if let messageId, !messageId.isEmpty {
            try await db.collection(FirestoreSchema.Collections.chats).document(chatId).updateData([
                FirestoreSchema.Fields.pinnedMessageId: messageId,
                FirestoreSchema.Fields.pinnedByUid: byUid,
                FirestoreSchema.Fields.pinnedAt: FieldValue.serverTimestamp(),
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ])
        } else {
            try await db.collection(FirestoreSchema.Collections.chats).document(chatId).updateData([
                FirestoreSchema.Fields.pinnedMessageId: "",
                FirestoreSchema.Fields.pinnedByUid: "",
                FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
            ])
        }
    }
}

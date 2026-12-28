import XCTest
import FirebaseFirestore
#if os(macOS)
@testable import CipherChatMac
#else
@testable import CipherChat
#endif

private final class InMemoryKeyStore: CryptoKeyStore {
    var storage: [String: Data] = [:]
    var forceUnreadable = false
    var forceSaveFail = false

    func readKey(account: String) -> KeyReadResult {
        if forceUnreadable { return .unreadable }
        guard let data = storage[account] else { return .notFound }
        return .found(data)
    }

    func saveKey(account: String, data: Data) -> Bool {
        if forceSaveFail { return false }
        storage[account] = data
        return true
    }

    func deleteKey(account: String) -> Bool {
        storage.removeValue(forKey: account)
        return true
    }
}

final class CipherChatTests: XCTestCase {

    func testReadMessagePreservesPartialDocuments() {
        let message = ChatRepository.readMessage(data: [
            "senderId": "alice", "ciphertextForSender": "CCV2:example"
        ], chatId: "thread-1", myUid: "alice", peerUid: "bob")
        XCTAssertEqual(message.chatId, "thread-1")
        XCTAssertEqual(message.senderId, "alice")
        XCTAssertEqual(message.receiverId, "bob")
        XCTAssertEqual(message.ciphertextForSender, "CCV2:example")
        XCTAssertEqual(message.messageType, MessageType.text.rawValue)
        XCTAssertNil(message.createdAt)
    }

    func testReadIncomingMessageInfersCurrentRecipient() {
        let message = ChatRepository.readMessage(data: [
            "senderUid": "bob", "ciphertextForReceiver": "CCV2:example", "messageType": "text"
        ], chatId: "thread-2", myUid: "alice", peerUid: "bob")
        XCTAssertEqual(message.receiverId, "alice")
        XCTAssertEqual(message.messageType, MessageType.text.rawValue)
    }

    func testMessagesDecodeWithoutDeletionFlags() throws {
        let reference = Firestore.firestore().collection("testReferences").document("message")
        let data: [String: Any] = [
            "chatId": "alice_bob", "senderId": "alice", "receiverId": "bob",
            "participantUids": ["alice", "bob"], "ciphertextForSender": "sender",
            "ciphertextForReceiver": "receiver", "messageType": "TEXT"
        ]
        let message = try Firestore.Decoder().decode(EncryptedMessage.self, from: data, in: reference)
        XCTAssertEqual(message.id, "message")
        XCTAssertNil(message.deletedForUids)
        XCTAssertNil(message.deletedForEveryone)
    }

    func testGroupMessagesDecodeWithoutDeletionFlags() throws {
        let reference = Firestore.firestore().collection("testReferences").document("groupMessage")
        let data: [String: Any] = [
            "groupId": "group", "senderId": "alice", "senderName": "Alice",
            "memberUids": ["alice", "bob"], "ciphertextsByUid": ["alice": "cipher"],
            "messageType": "TEXT"
        ]
        let message = try Firestore.Decoder().decode(GroupEncryptedMessage.self, from: data, in: reference)
        XCTAssertEqual(message.id, "groupMessage")
        XCTAssertNil(message.deletedForUids)
        XCTAssertNil(message.deletedForEveryone)
    }

    func testCachedKeyIsClearedOnSignOut() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let key = try crypto.getOrCreatePublicKeyBase64(uid: "alice")
        let context = EncryptionContext(conversationId: "c", messageId: "m", senderUid: "alice",
                                        recipientOrGroupId: "bob", messageType: .text)
        let ciphertext = try crypto.encrypt(plaintext: "hello", recipientPublicKeyBase64: key, context: context)
        XCTAssertEqual(try crypto.decrypt(ciphertext: ciphertext, myUid: "alice", context: context), "hello")
        crypto.clearCachedKeys()
        store.forceUnreadable = true
        XCTAssertThrowsError(try crypto.decrypt(ciphertext: ciphertext, myUid: "alice", context: context))
    }

    func testDeterministicChatIdIsOrderIndependent() {
        let a = ChatRepository.deterministicChatId("alice_uid", "bob_uid")
        let b = ChatRepository.deterministicChatId("bob_uid", "alice_uid")
        XCTAssertEqual(a, b)
        XCTAssertEqual(a, "alice_uid_bob_uid")
    }

    func testDirectEncryptAndDecryptRoundTrip() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let bobPub = try crypto.getOrCreatePublicKeyBase64(uid: "bob")
        let ctx = EncryptionContext(
            conversationId: "alice_bob",
            messageId: "msg_1",
            senderUid: "alice",
            recipientOrGroupId: "bob",
            messageType: .text
        )
        let ct = try crypto.encrypt(plaintext: "Hello encrypted world", recipientPublicKeyBase64: bobPub, context: ctx)
        let pt = try crypto.decrypt(ciphertext: ct, myUid: "bob", context: ctx)
        XCTAssertEqual(pt, "Hello encrypted world")
    }

    func testDecryptFailsWithWrongAssociatedData() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let bobPub = try crypto.getOrCreatePublicKeyBase64(uid: "bob")
        let sendCtx = EncryptionContext(conversationId: "c1", messageId: "m1", senderUid: "alice", recipientOrGroupId: "bob", messageType: .text)
        let wrongCtx = EncryptionContext(conversationId: "c1", messageId: "m2", senderUid: "alice", recipientOrGroupId: "bob", messageType: .text)

        let ct = try crypto.encrypt(plaintext: "secret", recipientPublicKeyBase64: bobPub, context: sendCtx)
        XCTAssertThrowsError(try crypto.decrypt(ciphertext: ct, myUid: "bob", context: wrongCtx)) { error in
            XCTAssertEqual(error as? CryptoError, .authenticationFailed)
        }
    }

    func testDecryptFailsWhenCiphertextIsModified() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let bobPub = try crypto.getOrCreatePublicKeyBase64(uid: "bob")
        let ctx = EncryptionContext(conversationId: "c1", messageId: "m1", senderUid: "alice", recipientOrGroupId: "bob", messageType: .text)

        var ct = try crypto.encrypt(plaintext: "secret", recipientPublicKeyBase64: bobPub, context: ctx)
        let last = ct.removeLast()
        ct.append(last == "A" ? "B" : "A")
        XCTAssertThrowsError(try crypto.decrypt(ciphertext: ct, myUid: "bob", context: ctx))
    }

    func testUnsupportedVersionRejected() {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        _ = try? crypto.getOrCreatePublicKeyBase64(uid: "bob")
        let ctx = EncryptionContext(conversationId: "c1", messageId: "m1", senderUid: "alice", recipientOrGroupId: "bob", messageType: .text)

        XCTAssertThrowsError(try crypto.decrypt(ciphertext: "CCIOS1:legacydata", myUid: "bob", context: ctx)) { error in
            XCTAssertEqual(error as? CryptoError, .unsupportedVersion)
        }
    }

    func testUnreadableKeychainNeverSilentlyRotatesKey() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let original = try crypto.getOrCreatePublicKeyBase64(uid: "alice")
        store.forceUnreadable = true

        XCTAssertThrowsError(try crypto.getOrCreatePublicKeyBase64(uid: "alice")) { error in
            XCTAssertEqual(error as? CryptoError, .keyUnavailable)
        }
        store.forceUnreadable = false
        XCTAssertEqual(try crypto.getOrCreatePublicKeyBase64(uid: "alice"), original)
    }

    func testAndroidTinkKeyRejectedByValidation() {
        let fakeTinkJsonB64 = Data(#"{"primaryKeyId":123,"key":[]}"#.utf8).base64EncodedString()
        XCTAssertThrowsError(try CryptoService.validatePublicKey(fakeTinkJsonB64)) { error in
            XCTAssertEqual(error as? CryptoError, .invalidPublicKey)
        }
    }

    func testGroupEnvelopeRoundTripAllMembersAndRejectsMissingKey() throws {
        let store = InMemoryKeyStore()
        let crypto = CryptoService(keyStore: store)
        let aPub = try crypto.getOrCreatePublicKeyBase64(uid: "alice")
        let bPub = try crypto.getOrCreatePublicKeyBase64(uid: "bob")
        let ctx = EncryptionContext(conversationId: "grp1", messageId: "gm1", senderUid: "alice", recipientOrGroupId: "grp1", messageType: .text)

        let envs = try crypto.encryptGroupEnvelope(
            plaintext: "Group hello",
            memberUids: ["alice", "bob"],
            publicKeysByUid: ["alice": aPub, "bob": bPub],
            context: ctx
        )
        XCTAssertEqual(try crypto.decryptGroupEnvelope(envelopeString: envs["alice"]!, myUid: "alice", context: ctx), "Group hello")
        XCTAssertEqual(try crypto.decryptGroupEnvelope(envelopeString: envs["bob"]!, myUid: "bob", context: ctx), "Group hello")

        XCTAssertThrowsError(
            try crypto.encryptGroupEnvelope(
                plaintext: "Should fail",
                memberUids: ["alice", "bob", "charlie"],
                publicKeysByUid: ["alice": aPub, "bob": bPub],
                context: ctx
            )
        ) { error in
            XCTAssertEqual(error as? CryptoError, .missingRecipientKey)
        }
    }

    func testAdminSelfProtectionAndCallStatusValidation() {
        XCTAssertTrue(AppConfig.isSelfAdminTarget(adminUid: "admin_1", targetUid: "admin_1"))
        XCTAssertFalse(AppConfig.isSelfAdminTarget(adminUid: "admin_1", targetUid: "user_2"))
        XCTAssertEqual(CallStatus(rawValue: "RINGING"), .ringing)
        XCTAssertEqual(CallStatus(rawValue: "ACTIVE"), .active)
        XCTAssertNil(CallStatus(rawValue: "INVALID_STATUS"))
    }
}

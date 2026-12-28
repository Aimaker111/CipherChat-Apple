import Foundation
import CryptoKit
import Security

enum CryptoError: LocalizedError, Equatable {
    case keyUnavailable
    case keyCreationFailed
    case keySaveFailed
    case invalidPublicKey
    case unsupportedVersion
    case malformedEnvelope
    case authenticationFailed
    case invalidPlaintext
    case missingRecipientKey
    case payloadTooLarge

    var errorDescription: String? {
        switch self {
        case .keyUnavailable:
            return "Your encryption key exists on this device but could not be read from the Keychain."
        case .keyCreationFailed:
            return "Could not create a device encryption key."
        case .keySaveFailed:
            return "Could not securely save your encryption key to the Keychain."
        case .invalidPublicKey:
            return "Recipient public key is invalid or uses an incompatible format (Android Tink keys are not yet supported on iOS)."
        case .unsupportedVersion:
            return "This message uses an unsupported encryption version."
        case .malformedEnvelope:
            return "This encrypted message is malformed or incomplete."
        case .authenticationFailed:
            return "Message authentication failed. It may have been modified or encrypted for a different key."
        case .invalidPlaintext:
            return "Message text could not be encoded safely."
        case .missingRecipientKey:
            return "A required recipient is missing a valid public key."
        case .payloadTooLarge:
            return "Message exceeds the maximum allowed size."
        }
    }

    var failureReason: DecryptionFailureReason {
        switch self {
        case .unsupportedVersion:
            return .unsupportedVersion
        case .keyUnavailable, .keyCreationFailed, .keySaveFailed, .missingRecipientKey:
            return .missingKey
        case .malformedEnvelope, .authenticationFailed, .invalidPlaintext, .invalidPublicKey, .payloadTooLarge:
            return .corruptedCiphertext
        }
    }
}

/// Canonical authenticated context bound to every CCV2 direct and group encryption.
struct EncryptionContext: Equatable {
    let protocolVersion: EncryptionVersion
    let conversationId: String
    let messageId: String
    let senderUid: String
    let recipientOrGroupId: String
    let messageType: MessageType

    init(
        protocolVersion: EncryptionVersion = .ccv2,
        conversationId: String,
        messageId: String,
        senderUid: String,
        recipientOrGroupId: String,
        messageType: MessageType
    ) {
        self.protocolVersion = protocolVersion
        self.conversationId = conversationId
        self.messageId = messageId
        self.senderUid = senderUid
        self.recipientOrGroupId = recipientOrGroupId
        self.messageType = messageType
    }

    /// Unambiguous length-prefixed UTF-8 encoding (`<byteLen>:<value>|...`).
    func canonicalAAD() -> Data {
        let parts = [
            protocolVersion.rawValue,
            conversationId,
            messageId,
            senderUid,
            recipientOrGroupId,
            messageType.rawValue
        ]
        let encoded = parts.map { part -> String in
            let byteCount = part.utf8.count
            return "\(byteCount):\(part)"
        }.joined(separator: "|")
        return Data(encoded.utf8)
    }
}

// MARK: - Key Storage Abstraction (Testable Keychain)
enum KeyReadResult {
    case found(Data)
    case notFound
    case unreadable
}

protocol CryptoKeyStore {
    func readKey(account: String) -> KeyReadResult
    func saveKey(account: String, data: Data) -> Bool
    func deleteKey(account: String) -> Bool
}

struct KeychainKeyStore: CryptoKeyStore {
    private let service = "com.aistudio.cipherchat.keys"

    func readKey(account: String) -> KeyReadResult {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return .notFound
        }
        guard status == errSecSuccess, let data = result as? Data, !data.isEmpty else {
            return .unreadable
        }
        return .found(data)
    }

    func saveKey(account: String, data: Data) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        // Never delete an existing identity if another creation races this one.
        var addQuery = query
        addQuery[kSecValueData as String] = data
        #if os(iOS)
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #else
        // Uses the user's macOS login Keychain without requiring a Data Protection
        // keychain-access-groups entitlement during local Xcode development.
        // For App Store / notarized builds, configure Data Protection Keychain + Keychain Sharing.
        #endif
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        return addStatus == errSecSuccess
    }

    func deleteKey(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

/// Real on-device E2EE implementing protocol `CCV2` (see `ENCRYPTION_PROTOCOL.md`).
/// Never logs private keys, shared secrets, plaintext, or full ciphertexts.
final class CryptoService {
    static let shared = CryptoService(keyStore: KeychainKeyStore())

    private static let hkdfSalt = Data("CipherChat-ECIES-v2-salt".utf8)
    private static let ephemPubKeyByteCount = 65 // Uncompressed NIST P-256 X9.63 point
    private static let minCombinedBoxByteCount = 12 + 16 // AES-GCM nonce + tag

    private final class CachedPrivateKey {
        let key: P256.KeyAgreement.PrivateKey
        init(_ key: P256.KeyAgreement.PrivateKey) { self.key = key }
    }

    private let keyStore: CryptoKeyStore
    private let privateKeys = NSCache<NSString, CachedPrivateKey>()

    func clearCachedKeys() { privateKeys.removeAllObjects() }

    init(keyStore: CryptoKeyStore) {
        self.keyStore = keyStore
    }

    // MARK: - Key Management
    func getOrCreatePublicKeyBase64(uid: String) throws -> String {
        let privateKey = try loadOrCreatePrivateKey(uid: uid)
        return privateKey.publicKey.x963Representation.base64EncodedString()
    }

    func loadExistingPublicKeyBase64(uid: String) throws -> String {
        let privateKey = try loadExistingPrivateKey(uid: uid)
        return privateKey.publicKey.x963Representation.base64EncodedString()
    }

    @discardableResult
    static func validatePublicKey(_ base64: String) throws -> P256.KeyAgreement.PublicKey {
        let trimmed = base64.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CryptoError.missingRecipientKey
        }
        guard trimmed.count <= FirestoreSchema.Limits.maxPublicKeyLength,
              let data = Data(base64Encoded: trimmed),
              data.count == ephemPubKeyByteCount,
              data.first == 0x04,
              let key = try? P256.KeyAgreement.PublicKey(x963Representation: data) else {
            throw CryptoError.invalidPublicKey
        }
        return key
    }

    static func emailSHA256(_ email: String) -> String {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let digest = SHA256.hash(data: Data(normalized.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Direct CCV2 Encryption
    func encrypt(plaintext: String, recipientPublicKeyBase64: String, context: EncryptionContext) throws -> String {
        let plaintextData = Data(plaintext.utf8)
        guard plaintextData.count <= FirestoreSchema.Limits.maxPlaintextBytes else {
            throw CryptoError.payloadTooLarge
        }
        let recipientKey = try Self.validatePublicKey(recipientPublicKeyBase64)
        return try sealBytes(plaintextData, recipientKey: recipientKey, aad: context.canonicalAAD())
    }

    func decrypt(ciphertext: String, myUid: String, context: EncryptionContext) throws -> String {
        let myPrivate = try loadExistingPrivateKey(uid: myUid)
        let data = try openBytes(ciphertext: ciphertext, myPrivateKey: myPrivate, aad: context.canonicalAAD())
        guard let text = String(data: data, encoding: .utf8) else {
            throw CryptoError.invalidPlaintext
        }
        return text
    }

    // MARK: - Group Envelope Encryption (1 payload + 1 wrapped key per member)
    /// Fails immediately if ANY member UID is missing a valid compatible public key.
    func encryptGroupEnvelope(
        plaintext: String,
        memberUids: [String],
        publicKeysByUid: [String: String],
        context: EncryptionContext
    ) throws -> [String: String] {
        let plaintextData = Data(plaintext.utf8)
        guard plaintextData.count <= FirestoreSchema.Limits.maxPlaintextBytes else {
            throw CryptoError.payloadTooLarge
        }
        let uniqueMembers = Array(Set(memberUids))
        guard !uniqueMembers.isEmpty else {
            throw CryptoError.missingRecipientKey
        }

        // Validate EVERY member key BEFORE encrypting or writing anything.
        var validatedKeys: [String: P256.KeyAgreement.PublicKey] = [:]
        validatedKeys.reserveCapacity(uniqueMembers.count)
        for uid in uniqueMembers {
            guard let b64 = publicKeysByUid[uid], !b64.isEmpty else {
                throw CryptoError.missingRecipientKey
            }
            validatedKeys[uid] = try Self.validatePublicKey(b64)
        }

        // Encrypt payload once with a fresh random AES-256 message key.
        let messageKey = SymmetricKey(size: .bits256)
        let aad = context.canonicalAAD()
        let sealedPayload = try AES.GCM.seal(plaintextData, using: messageKey, authenticating: aad)
        guard let combinedPayload = sealedPayload.combined else {
            throw CryptoError.authenticationFailed
        }
        let payloadB64 = combinedPayload.base64EncodedString()
        let rawMessageKey = messageKey.withUnsafeBytes { Data($0) }

        // Wrap the single message key individually for each verified member.
        var envelopesByUid: [String: String] = [:]
        envelopesByUid.reserveCapacity(uniqueMembers.count)
        for uid in uniqueMembers {
            guard let recipientKey = validatedKeys[uid] else {
                throw CryptoError.missingRecipientKey
            }
            let wrappedKey = try sealBytes(rawMessageKey, recipientKey: recipientKey, aad: aad)
            let envelope = GroupEnvelopeV2(v: EncryptionVersion.ccv2.rawValue, p: payloadB64, wk: wrappedKey)
            let encoded = try JSONEncoder().encode(envelope)
            envelopesByUid[uid] = EncryptionVersion.ccv2.wirePrefix + encoded.base64EncodedString()
        }
        return envelopesByUid
    }

    func decryptGroupEnvelope(envelopeString: String, myUid: String, context: EncryptionContext) throws -> String {
        guard envelopeString.hasPrefix(EncryptionVersion.ccv2.wirePrefix) else {
            throw CryptoError.unsupportedVersion
        }
        let b64 = String(envelopeString.dropFirst(EncryptionVersion.ccv2.wirePrefix.count))
        guard let jsonData = Data(base64Encoded: b64),
              let envelope = try? JSONDecoder().decode(GroupEnvelopeV2.self, from: jsonData) else {
            throw CryptoError.malformedEnvelope
        }
        guard envelope.v == EncryptionVersion.ccv2.rawValue else {
            throw CryptoError.unsupportedVersion
        }

        let myPrivate = try loadExistingPrivateKey(uid: myUid)
        let aad = context.canonicalAAD()
        let rawMessageKey = try openBytes(ciphertext: envelope.wk, myPrivateKey: myPrivate, aad: aad)
        guard rawMessageKey.count == 32 else {
            throw CryptoError.malformedEnvelope
        }

        guard let payloadData = Data(base64Encoded: envelope.p),
              payloadData.count >= Self.minCombinedBoxByteCount else {
            throw CryptoError.malformedEnvelope
        }

        let messageKey = SymmetricKey(data: rawMessageKey)
        do {
            let box = try AES.GCM.SealedBox(combined: payloadData)
            let plaintextData = try AES.GCM.open(box, using: messageKey, authenticating: aad)
            guard let text = String(data: plaintextData, encoding: .utf8) else {
                throw CryptoError.invalidPlaintext
            }
            return text
        } catch {
            throw CryptoError.authenticationFailed
        }
    }

    // MARK: - Low-level CCV2 ECIES Seal/Open
    private func sealBytes(_ bytes: Data, recipientKey: P256.KeyAgreement.PublicKey, aad: Data) throws -> String {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        let sharedSecret = try ephemeral.sharedSecretFromKeyAgreement(with: recipientKey)
        let symmetricKey = sharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Self.hkdfSalt,
            sharedInfo: aad,
            outputByteCount: 32
        )
        let sealed = try AES.GCM.seal(bytes, using: symmetricKey, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CryptoError.authenticationFailed
        }

        var packet = Data(capacity: Self.ephemPubKeyByteCount + combined.count)
        packet.append(ephemeral.publicKey.x963Representation)
        packet.append(combined)
        return EncryptionVersion.ccv2.wirePrefix + packet.base64EncodedString()
    }

    private func openBytes(ciphertext: String, myPrivateKey: P256.KeyAgreement.PrivateKey, aad: Data) throws -> Data {
        guard ciphertext.hasPrefix(EncryptionVersion.ccv2.wirePrefix) else {
            throw CryptoError.unsupportedVersion
        }
        let b64 = String(ciphertext.dropFirst(EncryptionVersion.ccv2.wirePrefix.count))
        guard let packet = Data(base64Encoded: b64),
              packet.count >= Self.ephemPubKeyByteCount + Self.minCombinedBoxByteCount else {
            throw CryptoError.malformedEnvelope
        }

        let ephemData = packet.prefix(Self.ephemPubKeyByteCount)
        let boxData = packet.dropFirst(Self.ephemPubKeyByteCount)
        guard let ephemeralPublic = try? P256.KeyAgreement.PublicKey(x963Representation: ephemData) else {
            throw CryptoError.malformedEnvelope
        }

        do {
            let sharedSecret = try myPrivateKey.sharedSecretFromKeyAgreement(with: ephemeralPublic)
            let symmetricKey = sharedSecret.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: Self.hkdfSalt,
                sharedInfo: aad,
                outputByteCount: 32
            )
            let box = try AES.GCM.SealedBox(combined: boxData)
            return try AES.GCM.open(box, using: symmetricKey, authenticating: aad)
        } catch {
            throw CryptoError.authenticationFailed
        }
    }

    // MARK: - Strict Keychain Loading (Never silently rotates an unreadable key)
    private func keyAccount(for uid: String) -> String {
        let sanitized = uid.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "_", options: .regularExpression)
        return "p256_\(sanitized)"
    }

    private func loadExistingPrivateKey(uid: String) throws -> P256.KeyAgreement.PrivateKey {
        let account = keyAccount(for: uid)
        if let cached = privateKeys.object(forKey: account as NSString) { return cached.key }
        switch keyStore.readKey(account: account) {
        case .found(let raw):
            guard let key = try? P256.KeyAgreement.PrivateKey(rawRepresentation: raw) else {
                throw CryptoError.keyUnavailable
            }
            privateKeys.setObject(CachedPrivateKey(key), forKey: account as NSString)
            return key
        case .notFound, .unreadable:
            throw CryptoError.keyUnavailable
        }
    }

    private func loadOrCreatePrivateKey(uid: String) throws -> P256.KeyAgreement.PrivateKey {
        guard !uid.isEmpty else {
            throw CryptoError.keyUnavailable
        }
        let account = keyAccount(for: uid)
        switch keyStore.readKey(account: account) {
        case .found(let raw):
            guard let key = try? P256.KeyAgreement.PrivateKey(rawRepresentation: raw) else {
                // Corrupt key exists — NEVER silently overwrite or rotate identity key.
                throw CryptoError.keyUnavailable
            }
            return key
        case .unreadable:
            // Keychain access error — NEVER silently overwrite or rotate identity key.
            throw CryptoError.keyUnavailable
        case .notFound:
            let created = P256.KeyAgreement.PrivateKey()
            let saved = keyStore.saveKey(account: account, data: created.rawRepresentation)
            guard saved else {
                throw CryptoError.keySaveFailed
            }
            return created
        }
    }
}

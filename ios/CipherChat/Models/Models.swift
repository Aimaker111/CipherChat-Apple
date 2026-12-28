import Foundation
import FirebaseFirestore

// MARK: - Explicit App & Listener State Machines
enum SessionState: Equatable {
    case loading
    case signedOut
    case signingIn
    case signedIn(UserProfile)
    case suspended(String)
    case failed(String)

    static func == (lhs: SessionState, rhs: SessionState) -> Bool {
        switch (lhs, rhs) {
        case (.loading, .loading), (.signedOut, .signedOut), (.signingIn, .signingIn):
            return true
        case let (.signedIn(a), .signedIn(b)):
            return a == b
        case let (.suspended(a), .suspended(b)):
            return a == b
        case let (.failed(a), .failed(b)):
            return a == b
        default:
            return false
        }
    }
}

enum LoadState<Value> {
    case idle
    case loading
    case loaded(Value)
    case failed(String)

    var value: Value? {
        if case let .loaded(v) = self { return v }
        return nil
    }

    var errorMessage: String? {
        if case let .failed(msg) = self { return msg }
        return nil
    }
}

// MARK: - Domain Enums
enum MessageType: String, Codable, CaseIterable {
    case text = "TEXT"
    case image = "IMAGE"
    case deleted = "DELETED"
}

enum CallType: String, Codable, CaseIterable {
    case voice = "VOICE"
    case video = "VIDEO"
    case screen = "SCREEN"

    var displayLabel: String {
        switch self {
        case .voice: return "Voice Signaling"
        case .video: return "Video Signaling"
        case .screen: return "Screen Signaling"
        }
    }
}

enum CallStatus: String, Codable, CaseIterable {
    case ringing = "RINGING"
    case active = "ACTIVE"
    case ended = "ENDED"
}

enum EncryptionVersion: String, Codable {
    case ccv2 = "CCV2"

    var wirePrefix: String { "\(rawValue):" }
}

enum DecryptionFailureReason: Equatable, Hashable {
    case unsupportedVersion
    case missingKey
    case corruptedCiphertext
    case unavailableOffline

    var userMessage: String {
        switch self {
        case .unsupportedVersion:
            return "Encrypted with an unsupported format (e.g. Android Tink key)."
        case .missingKey:
            return "Encryption key is unavailable on this device."
        case .corruptedCiphertext:
            return "This message could not be decrypted. It may use a different device key or be damaged."
        case .unavailableOffline:
            return "Message unavailable while offline."
        }
    }
}

// MARK: - User & Admin Models
struct UserProfile: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var uid: String = ""
    var displayName: String = ""
    var photoUrl: String?
    var bio: String?
    var emailHash: String?
    var publicKeyBase64: String = ""
    var verified: Bool = false
    var isOnline: Bool = false
    var lastSeenAt: Timestamp?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var resolvedId: String? {
        if !uid.isEmpty { return uid }
        if let id, !id.isEmpty { return id }
        return nil
    }

    var safeId: String {
        resolvedId ?? ""
    }

    var isOfficialAccount: Bool {
        resolvedId == AppConfig.officialUid
    }
}

struct UserPrivateInfo: Identifiable, Codable {
    @DocumentID var id: String?
    var uid: String = ""
    var email: String = ""
    var fcmToken: String?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?
}

struct BannedUser: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var uid: String = ""
    var displayName: String = ""
    var reason: String?
    var bannedByEmail: String = ""
    var bannedAt: Timestamp?

    var resolvedUid: String? {
        if !uid.isEmpty { return uid }
        if let id, !id.isEmpty { return id }
        return nil
    }
}

struct AdminUserRow: Identifiable, Hashable {
    let profile: UserProfile
    var email: String?
    var banRecord: BannedUser?
    var isSelfAdmin: Bool = false

    var id: String { profile.safeId }
    var isBanned: Bool { banRecord != nil }
}

// MARK: - 1-to-1 Chats
struct ChatThread: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var participantUids: [String] = []
    var lastSenderId: String = ""
    var lastReceiverId: String = ""
    var lastCiphertextForSender: String = ""
    var lastCiphertextForReceiver: String = ""
    var lastMessageType: String = MessageType.text.rawValue
    var lastMessageAt: Timestamp?
    var pinnedMessageId: String?
    var pinnedByUid: String?
    var pinnedAt: Timestamp?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var resolvedId: String? {
        guard let id, !id.isEmpty else { return nil }
        return id
    }

    var parsedLastMessageType: MessageType {
        MessageType(rawValue: lastMessageType) ?? .text
    }
}

struct EncryptedMessage: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var chatId: String = ""
    var senderId: String = ""
    var receiverId: String = ""
    var participantUids: [String] = []
    var ciphertextForSender: String = ""
    var ciphertextForReceiver: String = ""
    var messageType: String = MessageType.text.rawValue
    var deletedForUids: [String]?
    var deletedForEveryone: Bool?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var parsedMessageType: MessageType {
        MessageType(rawValue: messageType) ?? .text
    }
}

struct DecryptedPayload: Codable {
    var type: String = MessageType.text.rawValue
    var text: String = ""
    var imageB64: String?
    var storageUrl: String?
    var aesKeyB64: String?
    var ivB64: String?
    var replyToMessageId: String?
    var replyToSenderName: String?
    var replyToText: String?
    var forwarded: Bool?

    func toJSONString() throws -> String {
        let data = try JSONEncoder().encode(self)
        guard let json = String(data: data, encoding: .utf8) else {
            throw CryptoError.invalidPlaintext
        }
        return json
    }

    static func fromJSONString(_ json: String) -> DecryptedPayload? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(DecryptedPayload.self, from: data)
    }
}

struct ChatListItem: Identifiable, Hashable {
    let chatId: String
    let peerProfile: UserProfile
    let previewText: String
    let lastMessageAt: Date?
    let isOutgoing: Bool
    let messageType: MessageType
    var decryptionFailure: DecryptionFailureReason? = nil
    var isOfficialChannel: Bool = false

    var id: String { chatId }
}

struct DecryptedChatMessage: Identifiable, Hashable {
    let id: String
    let senderId: String
    let senderName: String
    let text: String
    let messageType: MessageType
    let createdAt: Date?
    let isOutgoing: Bool
    var replyToMessageId: String?
    var replyToSenderName: String?
    var replyToText: String?
    var forwarded: Bool = false
    var deletedForEveryone: Bool = false
    var isPinned: Bool = false
    var decryptionFailure: DecryptionFailureReason? = nil
    var isPending: Bool = false
}

// MARK: - Communities & Groups
struct Community: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var name: String = ""
    var description: String?
    var photoUrl: String?
    var creatorId: String = ""
    var memberUids: [String] = []
    var adminUids: [String] = []
    var updatesGroupId: String = ""
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var resolvedId: String? {
        guard let id, !id.isEmpty else { return nil }
        return id
    }
}

struct GroupChat: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var name: String = ""
    var description: String?
    var photoUrl: String?
    var creatorId: String = ""
    var memberUids: [String] = []
    var adminUids: [String] = []
    var communityId: String?
    var updatesChannel: Bool = false
    var lastSenderId: String?
    var lastSenderName: String?
    var lastCiphertextsByUid: [String: String]?
    var lastMessageType: String?
    var lastMessageAt: Timestamp?
    var pinnedMessageId: String?
    var pinnedByUid: String?
    var pinnedAt: Timestamp?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var resolvedId: String? {
        guard let id, !id.isEmpty else { return nil }
        return id
    }
}

struct GroupEncryptedMessage: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var groupId: String = ""
    var senderId: String = ""
    var senderName: String = ""
    var memberUids: [String] = []
    var ciphertextsByUid: [String: String] = [:]
    var messageType: String = MessageType.text.rawValue
    var deletedForUids: [String]?
    var deletedForEveryone: Bool?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var parsedMessageType: MessageType {
        MessageType(rawValue: messageType) ?? .text
    }
}

// MARK: - Group Envelope Wire Model (CCV2)
struct GroupEnvelopeV2: Codable {
    let v: String
    /// Shared AES-256-GCM sealed payload (nonce || ciphertext || tag), Base64 encoded.
    let p: String
    /// Per-member CCV2 wrapped 32-byte AES message key.
    let wk: String
}

// MARK: - Signaling-Only Ephemeral Calls
struct ActiveCall: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var callerId: String = ""
    var calleeId: String = ""
    var callerName: String = ""
    var calleeName: String = ""
    var participantUids: [String] = []
    var callType: String = CallType.voice.rawValue
    var status: String = CallStatus.ringing.rawValue
    var screenSharingBy: String?
    var createdAt: Timestamp?
    var updatedAt: Timestamp?

    var resolvedId: String? {
        guard let id, !id.isEmpty else { return nil }
        return id
    }

    var parsedCallType: CallType {
        CallType(rawValue: callType) ?? .voice
    }

    var parsedStatus: CallStatus {
        CallStatus(rawValue: status) ?? .ended
    }
}

struct RecentCallEntry: Identifiable, Codable, Hashable {
    let id: String
    let peerUid: String
    let peerName: String
    let callType: String
    let isOutgoing: Bool
    let finalStatus: String
    let timestamp: Date
}

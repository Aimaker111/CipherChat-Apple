import Foundation
import OSLog
import FirebaseAuth
import FirebaseFirestore

/// Centralized Firestore collection names, field names, and validation limits.
/// Must stay strictly aligned with `firestore.rules`.
enum FirestoreSchema {
    enum Collections {
        static let users = "users"
        static let privateInfo = "private"
        static let chats = "chats"
        static let messages = "messages"
        static let communities = "communities"
        static let groups = "groups"
        static let calls = "calls"
        static let bannedUsers = "bannedUsers"
        static let adminAuditLogs = "adminAuditLogs"
    }

    enum Docs {
        static let privateInfo = "info"
    }

    enum Fields {
        static let uid = "uid"
        static let displayName = "displayName"
        static let photoUrl = "photoUrl"
        static let bio = "bio"
        static let email = "email"
        static let emailHash = "emailHash"
        static let publicKeyBase64 = "publicKeyBase64"
        static let verified = "verified"
        static let isOnline = "isOnline"
        static let lastSeenAt = "lastSeenAt"
        static let createdAt = "createdAt"
        static let updatedAt = "updatedAt"

        static let participantUids = "participantUids"
        static let chatId = "chatId"
        static let senderId = "senderId"
        static let senderName = "senderName"
        static let receiverId = "receiverId"
        static let ciphertextForSender = "ciphertextForSender"
        static let ciphertextForReceiver = "ciphertextForReceiver"
        static let messageType = "messageType"
        static let lastSenderId = "lastSenderId"
        static let lastSenderName = "lastSenderName"
        static let lastReceiverId = "lastReceiverId"
        static let lastCiphertextForSender = "lastCiphertextForSender"
        static let lastCiphertextForReceiver = "lastCiphertextForReceiver"
        static let lastCiphertextsByUid = "lastCiphertextsByUid"
        static let lastMessageType = "lastMessageType"
        static let lastMessageAt = "lastMessageAt"
        static let pinnedMessageId = "pinnedMessageId"
        static let pinnedByUid = "pinnedByUid"
        static let pinnedAt = "pinnedAt"
        static let deletedForUids = "deletedForUids"
        static let deletedForEveryone = "deletedForEveryone"

        static let name = "name"
        static let description = "description"
        static let creatorId = "creatorId"
        static let memberUids = "memberUids"
        static let adminUids = "adminUids"
        static let updatesGroupId = "updatesGroupId"
        static let communityId = "communityId"
        static let updatesChannel = "updatesChannel"
        static let groupId = "groupId"
        static let ciphertextsByUid = "ciphertextsByUid"

        static let callerId = "callerId"
        static let calleeId = "calleeId"
        static let callerName = "callerName"
        static let calleeName = "calleeName"
        static let callType = "callType"
        static let status = "status"

        static let reason = "reason"
        static let bannedByEmail = "bannedByEmail"
        static let bannedAt = "bannedAt"

        static let action = "action"
        static let targetUid = "targetUid"
        static let adminUid = "adminUid"
        static let adminEmail = "adminEmail"
        static let timestamp = "timestamp"
    }

    enum Limits {
        static let maxDisplayName = 80
        static let maxBio = 160
        static let maxGroupName = 80
        static let maxGroupDescription = 240
        static let maxGroupMembers = 100
        static let maxReasonLength = 240
        static let maxPlaintextBytes = 65_536
        static let maxPublicKeyLength = 4096
        static let maxPhotoUrlLength = 65_536
        static let staleRingingTimeoutSeconds: TimeInterval = 60
    }

    static func userReadableError(_ error: Error) -> String {
        let nsError = error as NSError
        Logger(subsystem: "com.aistudio.cipherchat", category: "Auth")
            .error("userReadableError domain=\(nsError.domain, privacy: .public) code=\(nsError.code) desc=\(nsError.localizedDescription, privacy: .public)")
        if nsError.domain == FirestoreErrorDomain,
           let code = FirestoreErrorCode.Code(rawValue: nsError.code) {
            switch code {
            case .permissionDenied:
                return "You do not have permission to perform this action."
            case .unavailable, .deadlineExceeded:
                return "Network unavailable. Please check your connection and try again."
            case .unauthenticated:
                return "Your session expired. Please sign in again."
            case .notFound:
                return "The requested item no longer exists."
            case .failedPrecondition, .invalidArgument:
                return "This request could not be completed due to invalid or outdated data."
            default:
                return "A server error occurred. Please try again."
            }
        }
        if nsError.domain == AuthErrorDomain {
            switch nsError.code {
            case AuthErrorCode.networkError.rawValue:
                return "[AUTH-FIREBASE-NETWORK] Network error while signing in. Check your connection and try again."
            case AuthErrorCode.userDisabled.rawValue:
                return "[AUTH-FIREBASE-DISABLED] This Google account has been disabled in Firebase."
            case AuthErrorCode.invalidCredential.rawValue, AuthErrorCode.userTokenExpired.rawValue:
                return "[AUTH-FIREBASE-CREDENTIAL] Google returned an expired or invalid credential. Sign in again."
            case 17995:
                return "[AUTH-FIREBASE-INTERNAL] Firebase could not validate this Google credential. Verify the Firebase Google provider, OAuth client ID, and app bundle ID in the Firebase Console."
            default:
                return "[AUTH-FIREBASE-\(nsError.code)] Firebase rejected the Google credential."
            }
        }
        if nsError.domain == "CipherChatAuth" {
            switch nsError.code {
            case -1: return "[AUTH-CONFIG] Google Sign-In is not configured for this target."
            case -2: return "[AUTH-PRESENTER] No active app window is available for Google Sign-In."
            case -3: return "[AUTH-TOKEN] Google completed, but returned no ID token."
            case -4: return "[AUTH-CALLBACK] The Google callback URL scheme is missing or mismatched."
            default: return "[AUTH-APP-\(nsError.code)] (nsError.localizedDescription)"
            }
        }
        if nsError.domain == "com.google.GIDSignIn" {
            if nsError.code == -5 || nsError.localizedDescription.localizedCaseInsensitiveContains("cancel") {
                return "[AUTH-CANCELLED] Google sign-in was cancelled before returning to the app."
            }
            return "[AUTH-GOOGLE-\(nsError.code)] (nsError.localizedDescription)"
        }
        if let localized = error as? LocalizedError, let desc = localized.errorDescription, !desc.isEmpty {
            return desc
        }
        return "Something went wrong. Please try again."
    }

    static func isValidDocumentId(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= 128 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        return id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}


// xcode: set sdk=iOS

import Foundation
import FirebaseAuth

/// Central app configuration matching the CipherChat Android project & Firestore rules.
enum AppConfig {
    /// Named Cloud Firestore database created for CipherChat.
    static let firestoreDatabaseId = "ai-studio-android-cipherch-c092aadb-ade6-411a-b7fb-820402fd257d"

    /// Verified owner/admin email.
    /// IMPORTANT: This check is strictly for UI visibility.
    /// Real authorization is enforced server-side in `firestore.rules`.
    static let adminEmail = "tsotrade1@gmail.com"

    /// Official read-only updates channel pseudo-UID.
    static let officialUid = "cipherchat_official_updates"

    /// Current app version aligned with Android app/build.gradle.kts.
    static let appVersion = "8.0"
    static let buildNumber = 8

    static func isAdminUser(_ user: User?) -> Bool {
        guard let user, let email = user.email else { return false }
        return email.caseInsensitiveCompare(adminEmail) == .orderedSame && user.isEmailVerified
    }

    static func isSelfAdminTarget(adminUid: String, targetUid: String) -> Bool {
        !adminUid.isEmpty && adminUid == targetUid
    }

    static func isValidNamedDatabaseId(_ id: String = firestoreDatabaseId) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains("REPLACE_WITH")
    }
}

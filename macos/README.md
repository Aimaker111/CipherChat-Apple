# CipherChat for macOS (Native SwiftUI Target)

This folder (`macos/`) holds the **native macOS target** (`CipherChatMac`, bundle ID `com.aistudio.cipherchat.mac`, macOS 14.0+) separated from the iOS app files while sharing models, repositories, `CCV2` encryption, Firestore schema, themes, and compatible SwiftUI views from `../ios/CipherChat/`.

Both targets build from the single XcodeGen specification in `../ios/project.yml`.

## What Is Shared vs. Platform-Specific

- **Shared (`../ios/CipherChat/`):** `Models.swift`, `FirestoreSchema.swift`, `AppConfig.swift`, `AppState.swift`, `AuthService.swift`, `CryptoService.swift`, `ChatRepository.swift`, `GroupRepository.swift`, `CallRepository.swift`, `AdminRepository.swift`, `CipherTheme.swift`, `PlatformModifiers.swift`, `AvatarView.swift`, `ChatDetailView.swift`, `GroupChatView.swift`, `CallsView.swift`, `ActiveCallView.swift`, `SettingsView.swift`, `AdminConsoleView.swift`, `NewChatPickerSheet`, `CreateGroupOrCommunitySheet`.
- **iOS-only (`../ios/CipherChat/`):** `App/CipherChatApp.swift`, `App/Info.plist`, `Config/GoogleService-Info.plist.example`, `Services/AuthPresenter_iOS.swift`, `Views/Home/MainTabView.swift`, `Views/Login/LoginView.swift`.
- **macOS-only (`macos/CipherChatMac/`):** `App/CipherChatMacApp.swift`, `App/Info.plist`, `App/CipherChatMac.entitlements`, `Config/GoogleService-Info.plist.example`, `Services/AuthPresenter_macOS.swift`, `Views/MacMainView.swift`, `Views/MacLoginView.swift`, `Views/MacChatsSplitView.swift`, `Views/MacCommunitiesSplitView.swift`.
- **Tests:** Shared unit tests in `../ios/CipherChatTests/CipherChatTests.swift` run in both `CipherChatTests` (iOS) and `CipherChatMacTests` (macOS), plus macOS-specific tests in `macos/CipherChatMacTests/CipherChatMacPlatformTests.swift`.

## Honest Feature Status

- **Implemented:** Google Sign-In (`NSWindow` presenter), named Firestore database connection, real-time `SessionState` / `LoadState`, `CCV2` direct & group envelope encryption, communities & groups, admin console (client checks + server-enforced Firestore Rules + immutable `adminAuditLogs`), 19 themes, desktop `NavigationSplitView` sidebar & split-pane chats/groups, menu shortcuts (`⌘N`, `⌘1–4`, `⌘⇧A`, `⌘Return` send).
- **Signaling-only calls:** Voice/video/screen calls are signaling-only Firestore invites (auto-cleaned after 60s). Live WebRTC audio/video/screen media is **not** implemented.
- **Cross-platform encryption:** macOS and iOS share the exact `CCV2` protocol. Android uses Google Tink ECIES keysets, so **macOS/iOS ↔ Android message decryption is not yet supported.**
- **Admin deletion scope:** Client-side deletion removes Firestore profile and private email documents only — historical chats, groups, and the Firebase Auth login are not deleted client-side.

## Setup on macOS (Xcode 15.4+)

1. Extract `CipherChat-macOS.zip` (preserving the sibling `ios/` and `macos/` folders).
2. In **Firebase Console** → project `gen-lang-client-0941288482` → **Project Settings** → **Add Apple app**:
   - Bundle ID: `com.aistudio.cipherchat.mac`
   - Download `GoogleService-Info.plist` and place it at `macos/CipherChatMac/Config/GoogleService-Info.plist` (this filename is gitignored).
   - Confirm Google Sign-In is enabled in **Authentication → Sign-in method**.
   - Confirm the named Firestore database ID matches `AppConfig.firestoreDatabaseId`:
     `ai-studio-android-cipherch-c092aadb-ade6-411a-b7fb-820402fd257d`
3. Update `macos/CipherChatMac/App/Info.plist`:
   - Replace `com.googleusercontent.apps.REPLACE_WITH_MAC_REVERSED_CLIENT_ID` with the real `REVERSED_CLIENT_ID` from your macOS `GoogleService-Info.plist`.
4. Generate the Xcode project:
   ```bash
   brew install xcodegen   # if not installed
   cd ios
   xcodegen generate
   open CipherChat.xcodeproj
   ```
5. Select the **`CipherChatMac`** scheme (destination **My Mac**) to build and run macOS, or **`CipherChat`** to build and run iOS.
6. Run unit tests:
   - macOS tests: select `CipherChatMac` → **Product → Test** (`⌘U`).
   - iOS tests: select `CipherChat` + an iOS simulator → **Product → Test** (`⌘U`).

## Keychain & Signing Notes

- `CipherChatMac.entitlements` enables App Sandbox (`com.apple.security.app-sandbox`) and outbound networking (`com.apple.security.network.client`) so Firebase Auth, Firestore, and Google Sign-In can reach the network.
- For local development builds, `KeychainKeyStore` uses the user's macOS login Keychain without requiring a Data Protection `keychain-access-groups` entitlement. For **App Store / Developer ID notarized distribution**, enable the Keychain Sharing capability and add `kSecUseDataProtectionKeychain: true` + `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.

## Manual Verification Matrix (Run on Mac)

- [ ] `cd ios && xcodegen generate` succeeds cleanly with zero missing file paths.
- [ ] Both `CipherChat` (iOS 16.0+) and `CipherChatMac` (macOS 14.0+) compile without errors.
- [ ] Google Sign-In opens browser/sheet, redirects back via `REVERSED_CLIENT_ID`, and creates/loads user profile + Keychain key.
- [ ] Direct `CCV2` message round-trip works between two macOS accounts or between iOS and macOS.
- [ ] Group envelope send rejects missing/incompatible member keys (including Android Tink keys) and displays clear error bubbles.
- [ ] Sign out marks the user offline before clearing Firebase Auth and all local state.
- [ ] Quitting the macOS app (`⌘Q`) attempts a best-effort offline presence update.
- [ ] Suspended accounts are disconnected immediately and shown the suspension reason once.
- [ ] Admin console restricts self-ban/self-delete both in UI and server-side in Firestore Rules.

# CipherChat for iOS (SwiftUI + Xcode)

Native SwiftUI iOS client for CipherChat targeting **iOS 16.0+**, **Swift 5.9**, **Xcode 15.4+**, **Firebase iOS SDK 11.x**, and **Google Sign-In 7.x**.

> **Environment Note**: This iOS codebase was authored in a Linux Android build environment without macOS/Xcode. `xcodegen generate`, Swift compilation, XCTest, and UI tests **must be run on a Mac with Xcode 15.4+**.
>
> **macOS Companion Target**: A separate native macOS SwiftUI target (`CipherChatMac`, bundle ID `com.aistudio.cipherchat.mac`, macOS 14.0+) lives in `../macos/` and shares business logic, `CCV2` encryption, and compatible views with this project via `project.yml`. See `../macos/README.md` for macOS setup instructions.

## Current Feature Status (Honest Scope)
- **Implemented in source**:
  - Google Sign-In + Firebase Auth with explicit `SessionState` machine, single-flight sign-in guard, offline presence update on sign-out, and ban-first startup check
  - Real-time ban listener that signs out, detaches all listeners, clears cached state, and shows the suspension reason once
  - Named Firestore database (`ai-studio-android-cipherch-c092aadb-ade6-411a-b7fb-820402fd257d`)
  - On-device **CCV2** E2EE (Apple CryptoKit P-256 ECDH + HKDF-SHA256 + AES-256-GCM + strict Keychain error handling) — see [`ENCRYPTION_PROTOCOL.md`](ENCRYPTION_PROTOCOL.md)
  - 1-to-1 encrypted chats with atomic transaction chat summaries, pre-generated message IDs bound into canonical AAD, pinned message display + unpin, reply quote, delete-for-me, delete-for-everyone, retry-safe draft preservation, and explicit loading/empty/error states
  - Communities & Groups with group envelope encryption (1 AES-256 payload + per-member wrapped keys), pre-send check that **every** member has a valid public key, membership check before sending, atomic community + updates-channel creation, and non-dismissing error handling
  - Verified Admin Console (`tsotrade1@gmail.com`) with real error reporting, confirmation dialogs, busy-state disabling, admin self-protection (client + server), email lookup caching, and immutable `adminAuditLogs` entries
  - Explicit `LoadState<Value>` error propagation on every Firestore snapshot listener
  - 19 strict-polarity themes (8 Light, 11 Dark)
- **Explicitly NOT yet implemented (clearly labeled in UI)**:
  - **Cross-platform Android ↔ iOS decryption**: Android uses Google Tink ECIES JSON keysets while iOS uses `CCV2` CryptoKit envelopes. See `ENCRYPTION_PROTOCOL.md`.
  - **Real audio/video/screen call media**: Calls are currently **signaling-only** (ephemeral Firestore call invites, status transitions, and cleanup with stale-ring timeout). WebRTC media transport and CallKit are not included.
  - **Push notifications / Firebase Messaging**: Removed from `project.yml` until APNs/FCM registration and token lifecycle are implemented.
  - **Server-side Firebase Auth account deletion**: Client-side Admin Console deletes the Firestore profile and private email doc (and optionally bans the UID in `bannedUsers/{uid}`), **not** the underlying Firebase Authentication login or historical chat documents.

## Setup on macOS / Xcode
1. **Register the iOS app in Firebase Console**
   - Open project `gen-lang-client-0941288482` → **Project Settings** → **Add app** → **iOS**.
   - Bundle ID: `com.aistudio.cipherchat.mvqxtp`
   - Download `GoogleService-Info.plist` and place it at `CipherChat/Config/GoogleService-Info.plist`.
   - Confirm `.gitignore` keeps `GoogleService-Info.plist` out of source control.
2. **Validate the named Firestore database**
   - In Firebase Console → **Firestore Database**, confirm database ID `ai-studio-android-cipherch-c092aadb-ade6-411a-b7fb-820402fd257d` exists and has the latest `firestore.rules` deployed (matching `AppConfig.firestoreDatabaseId`).
3. **Configure Google Sign-In URL scheme**
   - Open `CipherChat/App/Info.plist`.
   - Replace `com.googleusercontent.apps.REPLACE_WITH_REVERSED_CLIENT_ID` with the `REVERSED_CLIENT_ID` value from your real `GoogleService-Info.plist`.
4. **Generate and open the Xcode project**
   ```bash
   brew install xcodegen   # one-time
   cd ios
   xcodegen generate
   open CipherChat.xcodeproj
   ```
5. **Run app & tests**
   - Select your Apple Developer Team under **Signing & Capabilities**.
   - Run `CipherChat` on an iOS 16+ simulator or device.
   - Run `CipherChatTests` (`Cmd + U`) to verify crypto, AAD, Keychain, group envelope, validation, and model tests.

## Manual Verification Matrix
- Fresh install & Google Sign-In (and cancelled sign-in / double-tap guard)
- Existing authenticated session relaunch (no duplicate listeners)
- Offline launch / network drop & recovery during send (draft preserved)
- Concurrent sends from two devices (latest summary preserved atomically)
- Missing or incompatible (Android Tink) recipient public key (blocked clearly)
- Reinstall with previous account (Keychain reset behavior explained)
- Banned account sign-in and mid-session ban (immediate kick + suspension alert once)
- Admin ban/unban/delete confirmation, failure propagation, and audit log write
- Non-admin attempting announcement channel write or private email read (rejected by rules)
- iPhone & iPad layouts in both Light and Dark themes

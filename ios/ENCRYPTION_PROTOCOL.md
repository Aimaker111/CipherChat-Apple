# CipherChat Encryption Protocol Specification (`CCV2`)

## Status & Cross-Platform Compatibility
- **iOS (`CipherChat-iOS`)** implements protocol **`CCV2`** using Apple **CryptoKit** + **iOS Keychain**.
- **Android (`CipherChat`)** currently uses **Google Tink** (`ECIES_P256_HKDF_HMAC_SHA256_AES128_GCM` JSON keysets).
- **Important**: Cross-platform Android ↔ iOS message decryption is **NOT supported yet**. Attempting to send to or decrypt a message from a peer whose public key uses Tink JSON format fails explicitly with `CryptoError.incompatiblePublicKey` / `CryptoError.unsupportedVersion` instead of silently storing unreadable ciphertext.

## Protocol Parameters (`CCV2`)
| Parameter | Value |
| --- | --- |
| Protocol version prefix | `CCV2:` |
| Identity key curve | NIST P-256 (`secp256r1`, `P256.KeyAgreement`) |
| Public key encoding | Base64 of raw X9.63 uncompressed point (65 bytes, prefix `0x04`) |
| Key agreement | Ephemeral-static ECDH (fresh ephemeral P-256 key per encryption) |
| KDF | HKDF-SHA256 |
| HKDF salt | UTF-8 bytes of `"CipherChat-ECIES-v2-salt"` |
| HKDF sharedInfo | Canonical Associated Data (AAD) UTF-8 bytes |
| Symmetric cipher | AES-256-GCM (32-byte key, 12-byte random nonce, 16-byte authentication tag) |
| Envelope encoding | `"CCV2:" + Base64(ephemPub[65] || nonce[12] || ciphertext || tag[16])` |
| Max plaintext bytes | 65,536 bytes (direct chat message) |
| Unsupported versions | Rejected immediately with `CryptoError.unsupportedVersion` |

## Canonical Associated Data (AAD)
Bound to every encrypted direct message and group message key wrap:
```
len:CCV2|len:conversationId|len:messageId|len:senderUid|len:recipientOrGroupId|len:messageType
```
Each segment is length-prefixed (`<byteLength>:<utf8Value>`) and joined by `|` so field boundaries are unambiguous and cannot collide.

## Group Envelope Encryption (`CCV2`)
1. Generate one random 32-byte AES-256 **message key** (`MK`).
2. Encrypt the message payload **once** using `AES-256-GCM(key: MK, aad: groupAAD)`.
3. Wrap `MK` individually for each verified member UID using `CCV2` P-256 ECDH + HKDF-SHA256 + AES-256-GCM.
4. Before sending, verify **every** current member has a valid P-256 public key. If any member is missing or uses an incompatible key format, abort the send before writing to Firestore.
5. Each member's `ciphertextsByUid[uid]` entry stores a Base64-encoded JSON envelope (`GroupEnvelopeV2`) containing the shared sealed payload (`p`) and that member's wrapped key (`wk`), keeping 100% compatibility with existing `firestore.rules`.

## Keychain Policy
- Stored under service `com.aistudio.cipherchat.keys`, account `p256_<uid>`.
- Accessibility: `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (does **not** migrate across devices or cloud backups).
- Keys persist across app restarts and sign-out/sign-in on the same device so historical messages stay readable.
- Reinstalling the app or erasing the device removes the Keychain key (previously received messages encrypted to the old key cannot be decrypted).
- `CryptoService` strictly distinguishes `errSecItemNotFound` (generate initial key) from any other Keychain error (return `CryptoError.keyUnavailable` without overwriting or rotating the identity key).
- `SecItemAdd` and `SecItemDelete` return codes are always checked.
- Private keys, shared secrets, plaintext, and full ciphertexts are never logged or included in UI errors.

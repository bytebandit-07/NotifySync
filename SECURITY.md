# Security Policy

## Supported Versions

Only the latest release line receives security fixes:

| Version | Supported |
| :--- | :--- |
| `2.2.x` | Yes |
| `2.1.x` | No |
| `< 2.1.0` | No |

## Threat Model Summary

NotifySync is designed with **client-side, zero-knowledge End-to-End Encryption (E2EE)**:

- **In-Transit & At-Rest Payload Privacy:** Notification titles, bodies, app metadata, and telemetry payloads are encrypted on-device with **AES-256-GCM** using a 256-bit room key and a fresh 96-bit random nonce per message before being written to Cloud Firestore.
- **Key Exchange:** Room keys are exchanged directly via QR code or wrapped with **PBKDF2-HMAC-SHA256** (100,000 iterations, random 128-bit salt) for manual pairing codes.
- **Key Storage:** Room keys are stored in `flutter_secure_storage` (backed by the Android Keystore).
- **Access Control:** Cloud Firestore access is restricted by [`firestore.rules`](firestore.rules) to authenticated members of each paired room.
- **Local Access Protection:** Optional biometric/PIN lock (`local_auth`) protects access to the app UI.

### Out of Scope / Residual Metadata

Because Cloud Firestore coordinates message delivery, standard transport/collection metadata (such as anonymous auth UIDs, pair IDs, and document timestamps) is visible to Firebase infrastructure even though payload contents are encrypted.

## Reporting a Vulnerability

If you believe you have discovered a security vulnerability in NotifySync (for example, in `CryptoService`, pairing, `firestore.rules`, or the Android native bridge):

1. **Do not open a public GitHub issue** with exploit details.
2. Report it privately using **[GitHub Security Advisories](https://github.com/bytebandit-07/NotifySync/security/advisories/new)** on this repository.
3. Alternatively, reach out to the maintainer (**Muhammad Talal**, `@bytebandit-07`) via GitHub with a concise summary, affected version, reproduction steps, and impact assessment.

Please allow reasonable time for triage, fix verification, and coordinated disclosure before sharing vulnerability details publicly.

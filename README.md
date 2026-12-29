# NotifySync

> Zero-knowledge, two-way **End-to-End Encrypted (E2EE)** notification sync and live device telemetry for Android — built with Flutter and Firebase.

[![Flutter CI](https://github.com/bytebandit-07/NotifySync/actions/workflows/ci.yml/badge.svg)](https://github.com/bytebandit-07/NotifySync/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/release-v2.2.0-blue.svg)](https://github.com/bytebandit-07/NotifySync/releases)
[![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.10.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-%3E%3D3.10.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

---

## The Problem

People who carry **two Android devices** (for example, a primary phone and a secondary/work phone) constantly run into friction:

- **Missed alerts & OTPs:** Important messages, calls, banking alerts, and one-time passwords arrive on the device left in another room or bag.
- **Privacy trade-offs:** Many existing notification-mirroring apps forward **plaintext** notification contents through third-party cloud servers.
- **Accounts & paywalls:** Most cross-device sync tools require mandatory accounts, email sign-ups, or recurring subscriptions.
- **No device context:** Forwarding a notification alone doesn't tell you if the other phone is at 8% battery, charging, offline, on Wi-Fi, or stuck in Do Not Disturb mode.
- **Unreliable background sync:** Sync services frequently die silently under Android background restrictions or lack a reliable way to locate a misplaced second phone.

## The Solution

**NotifySync** solves this with a **zero-knowledge, peer-paired architecture** designed for privacy, reliability, and clarity:

- **Encrypt before upload:** Every notification payload and telemetry update is encrypted locally on-device with **AES-256-GCM** using a shared 256-bit room key before it ever touches Cloud Firestore. Firebase never sees plaintext notification content.
- **Direct peer pairing (no account required):** Link two devices in seconds by scanning a **QR code** or entering a **manual pairing code** protected with 100,000-iteration **PBKDF2-HMAC-SHA256** key wrapping.
- **Two-way sync with smart controls:** Mirror notifications either way (or per device role) with per-app allowlist filtering, sent-by-me visibility, and a swipe-to-history 12-hour time-block feed.
- **Real-time device health:** Monitor the paired phone's battery, charging state, Wi-Fi SSID, cellular signal, and DND mode through a dedicated native Android plugin (`packages/device_telemetry`).
- **Actionable remote controls:** Trigger **Find My Device** with a custom alarm ringtone (and remote stop-ring), receive smart low-battery/full-charge/offline alerts, and lock the app with biometrics or PIN.

---

## Core Features

| Feature | Description |
| :--- | :--- |
| **Two-Way E2EE Notification Sync** | Mirror notifications between paired Android devices with per-app allowlist filtering and swipe-to-history **12-hour time blocks**. |
| **Zero-Knowledge Pairing** | Pair devices via **QR code** (`mobile_scanner` + `qr_flutter`) or manual code wrapped with **PBKDF2-HMAC-SHA256** (100,000 iterations). |
| **Live Device Telemetry** | Real-time battery level, charging state, Wi-Fi SSID, cellular/network status, and DND state via the custom `packages/device_telemetry` Android plugin. |
| **Smart Health Alerts** | Automatic local notifications for low battery (≤20%), full charge, and extended offline periods (15+ minutes). |
| **Find My Device** | Remote alarm trigger and remote stop-ring with support for a custom ringtone. |
| **Biometric / PIN App Lock** | Protect local notifications and pairing settings with `local_auth` and configurable lock timeouts. |
| **Modern Bento UI** | Dark Obsidian & WCAG-compliant Light Mode Bento themes, animated battery meters, custom iconography, and a 2.2s kinetic splash screen. |
| **Built-In Auto-Updater** | Checks GitHub Releases for new versions with automatic update alerts and a rate-limit-free GitHub redirect fallback. |

---

## Security & Encryption Architecture

NotifySync is built around a strict zero-knowledge client-side encryption model implemented in [`lib/services/crypto_service.dart`](lib/services/crypto_service.dart):

- **Payload Encryption:** `AES-256-GCM` authenticated encryption with:
  - 256-bit cryptographically random room keys (`Random.secure()`).
  - Fresh 96-bit (12-byte) random nonce generated per message.
  - 128-bit GCM authentication tag (`mac`) verified on every decrypt.
- **Manual Code Key Wrapping:**
  - When pairing via manual code instead of QR, the room key is wrapped using `PBKDF2-HMAC-SHA256` with **100,000 iterations** and a random 128-bit (16-byte) salt before encrypting with AES-256-GCM.
- **On-Device Key Storage:**
  - Room keys are stored exclusively on-device using [`flutter_secure_storage`](https://pub.dev/packages/flutter_secure_storage) (Android Keystore-backed encrypted storage).
- **Cloud Access Control:**
  - [`firestore.rules`](firestore.rules) enforces strict per-pair isolation, anonymous Firebase Auth identity binding, and schema validation so unauthorized clients cannot read or tamper with room documents.
- **No Plaintext Logging or Committed Secrets:**
  - Firebase configs (`google-services.json`), signing properties (`key.properties`), keystores (`*.jks`), and `.env*` files are excluded in [`.gitignore`](.gitignore).

For vulnerability reporting and our threat model, see [`SECURITY.md`](SECURITY.md).

---

## Tech Stack

- **Frontend / Mobile:** Flutter (`>=3.10.0`), Dart (`>=3.10.0`), Riverpod (`flutter_riverpod`)
- **Backend / Transport:** Firebase Core, Firebase Auth (anonymous), Cloud Firestore, Firebase Cloud Messaging
- **Cryptography & Security:** `cryptography` (AES-256-GCM, PBKDF2-HMAC-SHA256), `flutter_secure_storage`, `local_auth`
- **Local Storage:** Hive (`hive`, `hive_flutter`)
- **Background & Notifications:** `notification_listener_service`, `flutter_background_service`, `flutter_local_notifications`
- **Native Telemetry Plugin:** Custom Kotlin plugin at [`packages/device_telemetry`](packages/device_telemetry)
- **Pairing:** `mobile_scanner`, `qr_flutter`

---

## Project Structure

```text
NotifySync/
├── .github/
│   ├── ISSUE_TEMPLATE/          # Bug report & feature request templates
│   ├── PULL_REQUEST_TEMPLATE.md # PR checklist template
│   └── workflows/ci.yml         # Flutter analyze & test CI workflow
├── android/
│   ├── app/build.gradle.kts     # Conditional Google Services & signing config
│   └── key.properties.example   # Template for release signing config
├── lib/
│   ├── core/                    # Theme (Dark/Light Bento), shared widgets, splash, logo
│   ├── features/
│   │   ├── dashboard/           # Bento dashboard & shell navigation
│   │   ├── notifications/       # Live feed & 12h time-block history
│   │   ├── pairing/             # QR & manual code pairing screens
│   │   └── settings/            # Preferences, app allowlist, updater
│   ├── models/                  # Device role, pairing, and notification models
│   ├── services/                # Crypto, sync engine, telemetry, pairing, updater, lock
│   └── main.dart
├── packages/
│   └── device_telemetry/        # Custom Android Kotlin plugin for device telemetry
├── test/                        # Unit & widget tests (crypto, lock, retention, filter, updater)
├── firebase.json                # Firebase CLI configuration
├── firestore.rules              # Strict pair-isolated Firestore Security Rules
└── pubspec.yaml
```

---

## Getting Started

### Prerequisites

- **Flutter SDK:** `>=3.10.0` (verified on `3.38.7` stable)
- **Dart SDK:** `>=3.10.0`
- **Android SDK:** `minSdk 26` (Android 8.0+), `compileSdk 36`, `targetSdk 36`
- **Java / JDK:** JDK 17

### 1. Clone & Install Dependencies

```bash
git clone https://github.com/bytebandit-07/NotifySync.git
cd NotifySync
flutter pub get
```

### 2. Firebase Setup (Required for Full Sync)

1. Create a Firebase project and register an Android app with package name **`com.notifysync.app`**.
2. Enable **Anonymous Authentication** and **Cloud Firestore**.
3. Download `google-services.json` and place it at:
   ```text
   android/app/google-services.json
   ```
4. Deploy the security rules from this repository:
   ```bash
   firebase deploy --only firestore:rules
   ```

> **Note:** Local debug builds, `flutter analyze`, and `flutter test` still run cleanly **without** `google-services.json` because `android/app/build.gradle.kts` conditionally applies the Google Services plugin only when the file is present.

### 3. Android Release Signing Setup (Optional)

1. Generate a release keystore inside `android/keystore/` (already gitignored):
   ```bash
   mkdir -p android/keystore
   keytool -genkey -v -keystore android/keystore/notifysync-release.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias notifysync
   ```
2. Copy the example signing config and fill in your credentials:
   ```bash
   cp android/key.properties.example android/key.properties
   ```
3. Build a release APK:
   ```bash
   flutter build apk --release
   ```

> Never commit `android/key.properties`, `android/keystore/`, `*.jks`, or `google-services.json`.

### 4. Verify & Run Tests

```bash
flutter analyze
flutter test
```

---

## Documentation

- [Changelog](CHANGELOG.md) — Release history from `v2.0.0` through `v2.2.0`
- [Contributing Guide](CONTRIBUTING.md) — Branching, Conventional Commits, and PR expectations
- [Security Policy](SECURITY.md) — Threat model and vulnerability reporting process
- [License](LICENSE) — GNU General Public License v3.0 (GPLv3)

---

## Author

Built and maintained by **Muhammad Talal** ([@bytebandit-07](https://github.com/bytebandit-07)).

If you find NotifySync useful, consider starring the repository or opening an issue for ideas and improvements.

# Changelog

All notable changes to **NotifySync** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Professional `README.md` documenting the problem, solution, E2EE architecture, and setup steps.
- `LICENSE` (GNU GPLv3), `CHANGELOG.md`, `CONTRIBUTING.md`, and `SECURITY.md`.
- `android/key.properties.example` template for Android release signing.
- GitHub Actions CI workflow (`.github/workflows/ci.yml`) running `flutter analyze` and `flutter test`.
- GitHub issue templates (bug report, feature request) and pull request template.

### Changed
- Hardened root `.gitignore` with `android/build/`, `**/*.jks`, `**/*.keystore`, `**/*.p12`, and `.env*` patterns.

### Removed
- Untracked accidentally committed Gradle build artifact `android/build/reports/problems/problems-report.html`.

## [2.2.0] - 2026-12

### Added
- Swipe-to-history notification feed organized into 12-hour time blocks.
- Automatic GitHub Release update alerts with notification tap & cold-start handling.
- Wi-Fi SSID display in live device telemetry.
- Animated red-ring GitHub nameplate in Settings.

### Fixed
- Resolved all 7 CodeRabbit review findings on `v2.2.0`.

## [2.1.2] - 2026-12

### Fixed
- Added rate-limit-free GitHub Releases redirect fallback to `UpdateService`.

### Changed
- Bumped release version to `v2.1.2+4`.

## [2.1.1] - 2026-12

### Added
- 2.2-second kinetic outward-split splash screen.
- Minimalist settings layout with animated GitHub nameplate.

## [2.1.0] - 2026-12

### Added
- Play Protect hardening and package migration to `com.notifysync.app`.
- Remote stop-ring control for Find My Device with custom ringtone support.
- Built-in GitHub Releases updater.
- WCAG-compliant Light Mode Bento theme contrast improvements.
- Bespoke settings iconography and Logo 3 Sliced Kinetic Bars notification icons.

### Fixed
- Added `tools:replace` for `BackgroundService` `exported=false` in AndroidManifest.
- Resolved all CodeRabbit minor and security/stability audit findings.

## [2.0.0] - 2026-12

### Added
- NotifySync v2 Phase 1: Two-way AES-256-GCM E2EE notification sync over Cloud Firestore.
- Zero-knowledge QR code and PBKDF2-wrapped manual code pairing.
- Live device telemetry via native `packages/device_telemetry` Android plugin (battery, charging, DND, cellular).
- Find My Device alarm ring and smart battery/offline health alerts.
- Dark Obsidian Bento UI with animated battery meter.
- Multi-isolate background sync support, sent-by-me feed, remote mute, app lock timeout, and anti-spam popups.
- Unit and widget test suite (`crypto`, `app_lock`, `retention_policy`, `sync_filter`, `widget`).

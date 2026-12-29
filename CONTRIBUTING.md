# Contributing to NotifySync

Thank you for your interest in contributing to **NotifySync**! Contributions that improve reliability, privacy, UI polish, documentation, or test coverage are welcome.

## Development Workflow

1. **Fork & Branch:** Create a feature or fix branch from `main` (e.g. `feat/history-search`, `fix/pairing-timeout`).
2. **Install Dependencies:**
   ```bash
   flutter pub get
   ```
3. **Make Focused Changes:** Keep pull requests small, cohesive, and aligned with the existing architecture (`lib/core/`, `lib/features/`, `lib/models/`, `lib/services/`, `packages/device_telemetry/`).
4. **Verify Locally:** Both static analysis and tests must pass before opening a PR:
   ```bash
   flutter analyze
   flutter test
   ```
5. **Open a Pull Request:** Fill out the PR template and link any related issue.

## Commit Message Convention

This repository follows [Conventional Commits](https://www.conventionalcommits.org/):

- `feat:` — New user-facing features
- `fix:` — Bug fixes
- `docs:` — Documentation changes
- `refactor:` — Code restructuring without behavior changes
- `test:` — Adding or updating tests
- `chore:` — Tooling, dependencies, releases, or maintenance

Examples:
- `feat(settings): add quiet hours schedule toggle`
- `fix(updater): handle empty redirect Location header`
- `docs(repo): clarify Firebase setup instructions`

## Security & Secrets Hygiene

**Never commit confidential files or credentials**, including:

- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`
- `android/key.properties`
- `android/keystore/`, `*.jks`, `*.keystore`, `*.p12`
- `.env` or `.env.*` files (only `.env.example` may be committed)
- Hardcoded API keys, tokens, or passwords

If you discover a security vulnerability, **do not open a public issue** — follow [`SECURITY.md`](SECURITY.md) instead.

## Code Quality Notes

- Keep encryption logic centralized in `lib/services/crypto_service.dart` and cover any changes with unit tests in `test/crypto_service_test.dart`.
- Any changes to `firestore.rules` must preserve strict per-pair isolation and schema validation.
- Keep `README.md` and `CHANGELOG.md` updated when introducing user-visible changes.

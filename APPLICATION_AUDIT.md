# Application Audit

**Audit date:** November 30, 2026  
**Scope:** Read-only review of the Flutter app source, API/session services, user-facing flows, Android/iOS/web project configuration, and existing tests. Findings are limited to defects supported by code evidence; this is not a penetration test or a full security certification.

## Findings

### P1 - Trading-account creation can report success after the server fails

- **Evidence:** The live account flow calls the API at [`accounts_page.dart:1074`](lib/pages/accounts_page.dart#L1074), swallows any exception at [`accounts_page.dart:1095`](lib/pages/accounts_page.dart#L1095), then creates a local `BrokerAccount` and invokes `widget.onCreated` ([`accounts_page.dart:1098`](lib/pages/accounts_page.dart#L1098), [`accounts_page.dart:1111`](lib/pages/accounts_page.dart#L1111)). The demo flow repeats this pattern: it catches account-creation failures at [`demo_accounts_page.dart:492`](lib/pages/demo_accounts_page.dart#L492) and still adds a locally generated account at [`demo_accounts_page.dart:505`](lib/pages/demo_accounts_page.dart#L505).
- **Impact:** A timeout, network failure, or server rejection can produce live or demo account credentials and success notifications for accounts the server did not create. The timestamp-derived login is not server-validated and can collide.
- **Recommended fix:** Treat creation as successful only after the server confirms it and returns a valid account identifier. On failure, stop the loading state and show an actionable error without adding a local account or sending a success notification.

### P1 - Fund actions can use seeded account IDs and balances

- **Evidence:** [`funds_action_dialog.dart:64`](lib/pages/funds_action_dialog.dart#L64) initializes the account selector with hard-coded IDs `3311`, `3312`, and `3315` and sample balances. The live account fetch only replaces these entries when it receives a nonempty parsed list ([`funds_action_dialog.dart:143`](lib/pages/funds_action_dialog.dart#L143), [`funds_action_dialog.dart:183`](lib/pages/funds_action_dialog.dart#L183)). On an API error, empty result, or list whose entries are all filtered out, the seeded entries remain selectable. Deposit submission passes the selected ID to payment APIs ([`funds_action_dialog.dart:2246`](lib/pages/funds_action_dialog.dart#L2246)); withdrawal validation also trusts the selected seeded balance ([`funds_action_dialog.dart:2211`](lib/pages/funds_action_dialog.dart#L2211)).
- **Impact:** Users can see fabricated account balances, and a deposit request can be submitted with an unverified account ID. The withdrawal balance check can also be based on stale sample data.
- **Recommended fix:** Start with no selectable accounts and keep fund actions disabled until a verified live account list loads. Show an explicit load error or empty state; do not retain sample account data in production flows.

### P2 - Android live portfolio updates stop while the device is locked

- **Evidence:** The foreground portfolio service returns without polling when `PowerManager.isInteractive` is false ([`TradeLiveUpdateService.kt:114-118`](android/app/src/main/kotlin/com/example/crm_app/TradeLiveUpdateService.kt#L114)). This is the normal screen-off/locked-device state. Existing adaptive polling tests cover Dart-side intervals but not this native behavior ([`live_update_adaptive_polling_test.dart`](test/live_update_adaptive_polling_test.dart)).
- **Impact:** Position and P&L refreshes pause while the screen is off, so the foreground live monitor cannot report changes until the device becomes interactive again.
- **Recommended fix:** Keep polling in the foreground service while the screen is off, subject to the app's background execution and battery constraints, or clearly communicate that live monitoring pauses when locked.

### P2 - Logout removes the saved biometric credentials

- **Evidence:** Logout calls both `clearSessionCredentials()` and `clearCredentials()` in [`auth_api.dart:1488-1489`](lib/services/auth_api.dart#L1488). The biometric service documents that `clearSessionCredentials()` clears only the in-memory copy while retaining encrypted re-login credentials ([`biometric_sign_in.dart:63-67`](lib/biometric_sign_in.dart#L63)). The biometric test likewise expects persisted credentials to remain after the session copy is cleared ([`biometric_sign_in_test.dart:53-58`](test/biometric_sign_in_test.dart#L53)).
- **Impact:** When a user has enabled biometric sign-in, logging out deletes the credentials required for the next biometric login. The user must enter credentials again and re-enable or reconfigure biometric sign-in.
- **Recommended fix:** On logout, clear only the in-memory session credentials. Keep deleting persisted credentials for the explicit biometric-disable flow and any account/security flow that intentionally revokes them.

## Validation notes

- Existing tests were inspected for relevant expectations and coverage gaps; no files outside this report were changed.
- `flutter analyze` was started but did not produce output or finish in the available run window, so static-analysis status is unknown.
- No tests were run as part of this audit.
- The pre-existing audit markdown files were already marked deleted in the working tree. This request recreates `APPLICATION_AUDIT.md` with current findings; `APPLICATION_AUDIT_2026-11-28.md` remains untouched.

## Review contributors

- Authentication/API review: no additional confirmed service or API-consumer defects beyond biometric credential retention.
- UI/business-flow review: account-creation and fund-account fallback defects; no additional confirmed flow defects.
- Platform/configuration review: Android screen-off polling defect; no additional unconditional platform/configuration issue confirmed.

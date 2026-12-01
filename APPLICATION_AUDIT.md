# VTIndex Application Audit

**Audit date:** November 30, 2026  
**Scope:** Read-only review of the current Flutter application source, API/session services, Android/iOS/web configuration and native code, assets, and existing tests. This is a source review, not a penetration test or a production/backend verification.

## Finding addressed in this update

### P2 - Android portfolio polling no longer skips screen-off refreshes

- **Previous cause:** `refreshPortfolio()` returned immediately whenever `PowerManager.isInteractive` was false.
- **Fix:** Removed the screen-interactive early return from [`TradeLiveUpdateService.kt`](android/app/src/main/kotlin/com/example/crm_app/TradeLiveUpdateService.kt). The foreground service's existing scheduled refresh loop now attempts polling while the display is off.
- **Platform limit:** Android Doze and Low Power Standby can still defer background CPU/network activity, including for foreground services. This client-side change removes the app's own screen-off suppression; it cannot guarantee a 15-second refresh cadence under system idle restrictions. Android recommends FCM for timely downstream events while idle ([Doze and App Standby guidance](https://developer.android.com/training/monitoring-device-state/doze-standby), [PowerManager reference](https://developer.android.com/reference/android/os/PowerManager)).

## Previously reported issues rechecked

The following findings from earlier reports no longer reproduce in the current source:

- **Account creation fallback:** Live and demo account flows now require a server-provided account ID and surface creation errors ([`accounts_page.dart:1086`](lib/pages/accounts_page.dart#L1086), [`accounts_page.dart:1122`](lib/pages/accounts_page.dart#L1122), [`demo_accounts_page.dart:498`](lib/pages/demo_accounts_page.dart#L498), [`demo_accounts_page.dart:534`](lib/pages/demo_accounts_page.dart#L534)).
- **Seeded fund accounts:** The funds page now starts with an empty account list and blocks submission when no live account is loaded ([`funds_action_dialog.dart:66`](lib/pages/funds_action_dialog.dart#L66), [`funds_action_dialog.dart:2241`](lib/pages/funds_action_dialog.dart#L2241)).
- **Biometric password storage:** Biometric sign-in uses a device signing key and server challenge flow; legacy password storage is cleared rather than used ([`biometric_sign_in.dart:77`](lib/biometric_sign_in.dart#L77), [`biometric_sign_in.dart:88`](lib/biometric_sign_in.dart#L88), [`auth_api.dart:2509`](lib/services/auth_api.dart#L2509)).
- **Business-rule 403 logout:** The API client logs out for 401 responses and only for 403 responses whose body identifies an invalid or expired authentication token ([`auth_api.dart:279`](lib/services/auth_api.dart#L279)).
- **Trade analytics mock data:** Trade-pattern analysis loads closed positions from the API and derives displayed patterns from those results ([`trade_pattern_analysis_page.dart:169`](lib/pages/trade_pattern_analysis_page.dart#L169), [`trade_pattern_analysis_page.dart:369`](lib/pages/trade_pattern_analysis_page.dart#L369)).
- **Internal-transfer refresh:** Pull-to-refresh now calls `_loadLiveAccounts()` ([`internal_transfer_page.dart:195`](lib/pages/internal_transfer_page.dart#L195)).

## Validation and limits

- Three read-only reviews covered API/authentication, user-facing flows, and platform/configuration/tests. No additional current, evidence-backed defects were confirmed in those areas.
- Existing tests were inspected; no tests were run for this audit.
- `:app:compileDebugKotlin` passed. No test suite or on-device Doze test was run for this fix.
- Test and analyzer results recorded in earlier audit files were not rerun and are not re-certified by this pass.
- Android locked-screen service behavior is not covered by the existing Dart polling tests.
- Backend behavior, production Firebase configuration, and iOS release behavior were not exercised.

## Review contributors

- **Authentication/API:** Verified hardware-key biometric flow and 403 handling; no additional confirmed defects.
- **UI/business flows:** Verified previous account-creation and funds-account findings are fixed; no additional confirmed defects.
- **Platform/configuration:** Confirmed the Android screen-off polling gap; no additional unconditional platform/build defect was confirmed.

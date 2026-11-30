# VTIndex CRM Application Audit

**Audit date:** 2026-11-30
**Scope:** Flutter client source, Android release/network configuration, and the repository Flutter test suite.
**Validation:** Static analysis, complete Flutter test run, source inspection, and Android build configuration review.

## Executive Summary

- `flutter analyze` passes with **no issues**.
- `flutter test` reports **160 passed and 58 failed** out of 218 tests.
- The highest-risk remaining finding is the biometric flow continuing to store and replay the account password.
- The test suite is not currently reliable as a release gate because of stale fixtures/assertions and unbounded animation settling.
- Security Center password verification, MAM trading-status confirmation, MAM settlement guards, Android cleartext restrictions, predictive back, and Android R8 configuration have been remediated in the current working tree.

## Findings

### APP-01 - Biometric sign-in stores and replays a reusable password

**Priority:** P1 - High
**Evidence:** [`lib/biometric_sign_in.dart`](./lib/biometric_sign_in.dart), [`lib/pages/login_page.dart`](./lib/pages/login_page.dart)

The biometric service stores the login identifier and raw password in `FlutterSecureStorage`, then reads both values and submits the password through the normal credential login flow.

**Impact:** A compromised app runtime or extracted secure-storage data can recover a reusable account credential. Password changes elsewhere can also invalidate the stored credential.

**Recommended action:** Replace credential replay with server-supported cryptographic biometric authorization: hardware-backed key generation, public-key registration, challenge signing, and short-lived token exchange. Until the server feature exists, avoid retaining the password beyond the active session and clear stored credentials on explicit logout and server rejection.

### APP-02 - The full widget test suite is not release-ready

**Priority:** P1 - High
**Evidence:** Complete `flutter test` run on 2026-11-30.

The suite reports 160 passing and 58 failing tests. Failures are concentrated in profile, navigation/back, Security Center, accounts, activity, funds, trade report, and fixture-dependent flows.

**Impact:** CI cannot reliably distinguish existing stale expectations from new regressions.

**Recommended action:** Triage failures by suite, install deterministic AuthApi fixtures, mock HTTP and platform channels, update stale UI text/data, and make test setup independent.

### APP-03 - Test reliance on unbounded settling is unstable

**Priority:** P1 - High
**Evidence:** 310 occurrences of `pumpAndSettle()` across `test/*.dart`, including progress indicators, bottom sheets, splash/video content, and periodic app refreshes.

**Impact:** `pumpAndSettle()` can time out for legitimate continuous animations or scheduled refreshes, creating false failures and slow suites.

**Recommended action:** Replace unbounded settling with explicit bounded pumps, mock timers/network dependencies, and finder/time-based waits that cover only the transition under test.

### APP-04 - Stale tests assert removed or changed UI contracts

**Priority:** P1 - High
**Evidence:** Failures include outdated account names, fixed balances, removed Security tab/profile structure, and old modal titles.

Examples include:

- [`test/accounts_page_test.dart`](./test/accounts_page_test.dart)
- [`test/activity_page_test.dart`](./test/activity_page_test.dart)
- [`test/dashboard_header_test.dart`](./test/dashboard_header_test.dart)
- [`test/profile_page_test.dart`](./test/profile_page_test.dart)
- [`test/security_center_test.dart`](./test/security_center_test.dart)

**Impact:** Tests fail despite current UI behavior and can hide genuine regressions behind repeated false failures.

**Recommended action:** Align assertions to current page contracts and use stable semantic labels or keys instead of volatile values and exact demo data.

### APP-05 - AppShell performs broad state rebuilds for focus and metrics changes

**Priority:** P2 - Medium
**Evidence:** [`lib/main.dart`](./lib/main.dart), `_handleFocusChange()` and `didChangeMetrics()`

Focus and viewport metric changes can call `setState()` for the entire app shell.

**Impact:** Keyboard or focus transitions can rebuild primary page trees, increasing frame latency and intermittent test instability.

**Recommended action:** Scope rebuild state to keyboard/layout-dependent widgets or isolate focus and metrics listeners in smaller ValueListenableBuilder widgets.

### APP-06 - Async account loading needs stronger mounted-state protection

**Priority:** P2 - Medium
**Evidence:** [`lib/main.dart`](./lib/main.dart), `_performLoadTradingAccounts()` and `_accountsLoadFuture`

The account refresh can be in flight while a widget is disposed or removed.

**Impact:** A late completion or loading-state mutation can produce a post-disposal state update.

**Recommended action:** Check `mounted` before every state mutation and centralize the async result update behind a generation/load guard.

### APP-07 - Several controls lack complete accessibility labels

**Priority:** P2 - Medium
**Evidence:** [`lib/pages/broker_screens.dart`](./lib/pages/broker_screens.dart), [`lib/pages/support_legal_pages.dart`](./lib/pages/support_legal_pages.dart)

The center quick-actions control and some icon-only close, refresh, remove-file, and attachment controls have no reliable tooltip or semantics label.

**Impact:** Screen-reader users and keyboard/mouse users receive unclear or unnamed controls.

**Recommended action:** Add `Semantics` labels and descriptive `Tooltip` values to every icon-only action.

### APP-08 - Inactive primary tabs remain mounted

**Priority:** P2 - Medium
**Evidence:** [`lib/main.dart`](./lib/main.dart), primary tab stack

Inactive tabs are excluded from ticking, layout, pointer input, and semantics, but remain resident in the widget tree.

**Impact:** The app retains more state and rebuild cost than an on-demand tab implementation.

**Recommended action:** Lazily construct inactive tabs or use an explicit state-preserving tab controller while avoiding unnecessary mounted widgets.

### APP-09 - Logout and biometric preference policy are inconsistent

**Priority:** P2 - Medium
**Evidence:** [`lib/services/auth_api.dart`](./lib/services/auth_api.dart), [`lib/pages/login_page.dart`](./lib/pages/login_page.dart), [`lib/biometric_sign_in.dart`](./lib/biometric_sign_in.dart)

Logout clears saved biometric credentials but leaves the biometric enabled preference unchanged. The login screen can therefore offer a biometric action that has no credentials to use.

**Impact:** A logged-out user receives a misleading biometric-sign-in option and must fall back to password sign-in.

**Recommended action:** Choose one consistent policy. Either disable the biometric preference and hide the option when credentials are deleted, or preserve credentials only by retaining an explicit opt-in and documented re-login behavior.

### APP-10 - Android debug cleartext configuration is structurally invalid

**Priority:** P2 - Medium
**Evidence:** [`android/app/src/main/res/xml/network_security_config.xml`](./android/app/src/main/res/xml/network_security_config.xml), [`android/app/src/main/AndroidManifest.xml`](./android/app/src/main/AndroidManifest.xml)

The `<domain-config cleartextTrafficPermitted="true">` element is nested inside `<debug-overrides>`, where Android uses that section primarily for trust-anchor overrides rather than as a general cleartext domain configuration.

**Impact:** Debug localhost cleartext traffic may not behave as intended, and the network policy may vary across Android builds.

**Recommended action:** Keep the release configuration deny-by-default. Put development-only cleartext domains in a valid debug resource overlay or dedicated debug flavor, and verify the generated debug and release network-security manifests.

## Test Failure Concentration

| Test suite | Failed tests |
|---|---:|
| `profile_page_test.dart` | 9 |
| `mobile_back_navigation_test.dart` | 5 |
| `security_center_test.dart` | 5 |
| `accounts_page_test.dart` | 5 |
| `security_center_biometric_test.dart` | 4 |
| `trade_report_page_test.dart` | 4 |
| `funds_page_test.dart` | 4 |
| `activity_page_test.dart` | 4 |
| `internal_transfer_page_test.dart` | 3 |
| `more_profile_card_test.dart` | 3 |
| `dashboard_header_test.dart` | 2 |
| `nav_bar_test.dart` | 2 |
| `floating_bottom_bar_keyboard_test.dart` | 2 |
| `pool_analytics_navigation_test.dart` | 2 |
| `partnership_page_test.dart` | 2 |
| `quick_actions_api_test.dart` | 1 |
| `page_scroll_reset_test.dart` | 1 |

The remaining suites were included in the 160 passing tests.

## Remediated in the Current Working Tree

- Server-side Security Center password verification is implemented and rejects failed/false responses.
- MAM trading status is parsed from canonical server fields instead of blindly following the requested action.
- MAM settlement execution is guarded against duplicate/concurrent requests and requires a positive pending balance.
- Android cleartext exceptions are scoped to debug overrides.
- Android predictive back is enabled.
- Android release builds require a configured production keystore and enable R8/resource shrinking.
- Logout clears the active biometric credential cache and secure stored credentials.
- MAM and dashboard stale test expectations received initial deterministic/bounded-pump cleanup.
- Static analysis is currently clean.

## Validation Record

| Check | Result |
|---|---|
| `flutter analyze` | Passed - no issues |
| `flutter test` | Failed - 160 passed, 58 failed |
| Android debug APK build | Passed |
| Backend/live-service verification | Not performed |
| iOS release configuration review | Not performed |
| Penetration testing | Not performed |

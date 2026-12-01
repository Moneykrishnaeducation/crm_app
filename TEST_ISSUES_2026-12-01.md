# Flutter Test Suite Issues — 2026-12-01

**Baseline (`1116e88` + audit fixes):** 185 passed, 36 failed across 12 test files.  
**Resolved Status:** **221 passed, 0 failed** (`flutter test` — All tests passed, `flutter analyze` — No issues found).

---

## Summary by Root Cause

| Category | Files Affected | Failures | Root Cause |
|---|---|---|---|
| Missing `flutter_secure_storage` / `AuthApi` channel mock | `dashboard_header_test.dart`, `mobile_back_navigation_test.dart`, `nav_bar_test.dart`, `security_center_test.dart` | 15 | `AuthApi.instance.resetForTesting()` or `AppShell` invokes `flutter_secure_storage` / HTTP without a test channel mock or `AuthApi` seed. |
| Stale UI text / copy / button label assertions | `security_center_biometric_test.dart`, `accounts_page_test.dart`, `funds_page_test.dart`, `activity_page_test.dart`, `trade_report_page_test.dart`, `partnership_page_test.dart` | 18 | Widget tests assert against outdated labels (e.g., `"Protected by 256-bit encryption..."`, `"Position Total P&L"`, `"CONTINUE"`, `"CHOOSE NEW LEVERAGE RATIO"`, `"Open Live Account"`, `"Select Date Range"`) or old mock account IDs (`3315`). |
| Unmocked live API / `PammPage` / `TradePatternAnalysisPage` / `InternalTransfer` | `pool_analytics_navigation_test.dart`, `internal_transfer_page_test.dart` | 3 | Tests need mocked `AuthApi` HTTP client or updated assertions matching the current live-only empty states and transfer API flow. |

---

## Detailed Checklist (12 Files, 36 Failures)

### 1. `test/dashboard_header_test.dart` (3 failures)
- `Common brand header is applied on primary tabs and detail pages work correctly`
- `Search and Notifications open animated bottom sheets instead of popups`
- `Header sheets close when tapping outside`
- **Cause:** `MissingPluginException` on `plugins.it_nomads.com/flutter_secure_storage` (`delete`) during `AuthApi.instance.resetForTesting()` in `setUp`.
- **Fix:** Mock the `plugins.it_nomads.com/flutter_secure_storage` MethodChannel in `setUpAll` / `setUp`.

### 2. `test/nav_bar_test.dart` (5 failures)
- `tapping + opens quick actions modal sheet and shows all actions`
- `all quick action items trigger their corresponding callbacks`
- `quick actions bottom popup renders animated header, badge, and close button`
- `quick actions "Create demo account" opens demo account creation popup in AppShell`
- `quick actions and account sheets dismiss when tapping outside`
- **Cause:** Missing `flutter_secure_storage` mock / `AppShell` navigation state or updated quick-action sheet labels/callbacks.
- **Fix:** Mock secure storage / `AuthApi` test state and align assertions with current `BrokerBottomNavigation` & `AppShell` quick-action sheets.

### 3. `test/mobile_back_navigation_test.dart` (5 failures)
- `navigating Dashboard -> Trading Accounts -> Account Details and pressing back step-by-step returns to Trading Accounts, Dashboard, and allows system pop`
- `navigating More -> Settings -> Theme Mode and pressing back step-by-step returns cleanly`
- `bottom sheet quick actions dismiss cleanly on mobile back without altering page`
- `bottom sheet account creation modals dismiss cleanly on back`
- `header back button triggers exact same back navigation behavior as system back`
- **Cause:** `AppShell` shows `LoginPage` or unauthenticated/loading state without seeded session/accounts, plus updated UI labels (`"TOTAL TRADING PORTFOLIO"` vs `"TOTAL BALANCE"`, Theme Mode labels).
- **Fix:** Seed authenticated `AuthApi` state / mock HTTP responses and update stale text assertions.

### 4. `test/security_center_biometric_test.dart` (4 failures)
- `when biometric is disabled, password bottom sheet opens, and entering password verifies`
- `dismissing or closing bottom sheet returns false or null`
- `when biometric fails, falls back to password bottom sheet with fingerprint shortcut`
- `when biometric throws exception, falls back to password bottom sheet`
- **Cause:** Stale modal copy assertions (e.g., `"Protected by 256-bit encryption. Your password is not stored."`, `"Verify your identity"`) or modal layout/button changes in `VerifySecurityPasswordModal`.
- **Fix:** Inspect `VerifySecurityPasswordModal` in `lib/pages/security_center_page.dart` and align test expectations with the current UI copy and behavior.

### 5. `test/security_center_test.dart` (2 failures)
- `VerifySecurityPasswordModal renders correctly, toggles obscure text, and validates`
- `AppShell navigates to Security Center after password verification`
- **Cause:** Stale copy in `VerifySecurityPasswordModal` and missing secure-storage/auth mock in `AppShell` test.
- **Fix:** Update modal text assertions and seed `AuthApi` / secure storage mocks.

### 6. `test/accounts_page_test.dart` (2 failures)
- `settings button opens change investor password bottom popup and flows through continue, confirm, and done in same sheet`
- `settings button opens update leverage function, selects new leverage, and updates account leverage`
- **Cause:** Button/heading labels changed (`"CONTINUE"`, `"CHOOSE NEW LEVERAGE RATIO"`) and/or `AuthApi` HTTP calls need mocking.
- **Fix:** Update text finders to match current sheets and mock `AuthApi` HTTP responses for investor password & leverage update.

### 7. `test/activity_page_test.dart` (4 failures)
- `renders account selector bar, hero card, 4 tabs, and No Data without fallback`
- `tapping Trade Report navigates to TradeReportPage and can pop back`
- `switching account updates selected account and zero balance for 3315`
- `Funds tab only shows selected account transactions when switched`
- **Cause:** Hero card label changed from `"Position Total P&L"` to current label; `TradeReportPage` navigation/pop and account-switching assertions need `AuthApi` mock / updated labels.
- **Fix:** Align finders with current `BrokerTransactionsPage` and mock `AuthApi` responses.

### 8. `test/trade_report_page_test.dart` (3 failures)
- `renders all visual components matching design reference`
- `account switcher modal opens and selects account`
- `date range filter picker modal opens and applies preset`
- **Cause:** Account IDs / date picker sheet title (`"Select Date Range"`) / visual layout assertions drifted from current `TradeReportPage`.
- **Fix:** Update test fixtures and finders to match current `TradeReportPage`.

### 9. `test/funds_page_test.dart` (3 failures)
- `Deposit navigates to dedicated BrokerFundsPage without Dialog popup`
- `Withdraw navigates to dedicated BrokerFundsPage with full forms and returns via header back button`
- `Deposit flow handles method switching, validation, and response bottom sheet`
- **Cause:** `BrokerFundsPage` / `funds_action_dialog.dart` UI and `AuthApi` responses changed.
- **Fix:** Update test mocks and finders to match current deposit/withdrawal pages.

### 10. `test/internal_transfer_page_test.dart` (1 failure)
- `executing valid transfer completes successfully and updates balance`
- **Cause:** `BrokerInternalTransferPage` now calls `AuthApi.instance.internalTransfer` over HTTP instead of completing locally without an API mock.
- **Fix:** Inject `MockClient` via `AuthApi.instance.setHttpClientForTesting(...)` returning a valid transfer response.

### 11. `test/pool_analytics_navigation_test.dart` (2 failures)
- `TradePatternAnalysisPage never shows sample analytics without live data`
- `PammPage does not expose fabricated manager cards when live data is unavailable`
- **Cause:** Unmocked `AuthApi` / `PammPage` skeleton or empty-state rendering / button finder mismatch.
- **Fix:** Inspect current `TradePatternAnalysisPage` and `PammPage` empty/loading states and update test setup/assertions.

### 12. `test/partnership_page_test.dart` (2 failures)
- `renders approved dashboard in Light Mode and invokes onBack`
- `Model Parsing, Safe Numerics, and Modal Lifecycle PartnershipDashboardView invokes onBack when provided`
- **Cause:** `PartnershipDashboardView` layout/overflow or `onBack` button finder / `AuthApi` mock mismatch.
- **Fix:** Inspect `PartnershipDashboardView` and align test surface size / mocks / finders.

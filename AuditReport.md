# VTIndex CRM App — Full Application Audit (`2026-11-28`)

**Project:** `crm_app` — *VTIndex - Institutional Client Trading & CRM Portal* (`pubspec.yaml` v`1.0.0+1`, Dart SDK `^3.13.7`)  
**Scope:** Full codebase audit covering **72** Dart source files in `lib/` and **41** test files in `test/`  
**Verification Baseline:**
- `flutter analyze`: **0 issues** (`No issues found! (ran in 9.6s)`)
- `flutter test` (full suite): **159 passed, 60 failed** (219 total tests across 41 files; failures concentrated in 18 test files)

---

## 1. Executive Summary

| Severity | Count | Key Themes |
|---|---:|---|
| **Critical** | 4 | Fabricated analytics & mock accounts shown as live data (`TradePatternAnalysisPage`, `MamAvailablePage`), hardcoded `'0.00'` overriding computed P&L/Credit (`TradeReportPage`), unbounded `Spacer()` mobile layout crash (`TradePatternAnalysisPage`) |
| **High** | 13 | `403` business-rule denials triggering full session logout, mock accounts/preview copy on live `Funds` page, double-submit in `Profile` edit sheet, biometric toggle/credential bugs, fake offline account creation on API failure, missing `ctx.mounted` / request-ID race guards, silent error swallowing in Partnership sub-pages, missing deposit min & multiplier/amount validation |
| **Medium** | 23 | `logout()` wiping biometric credentials, stale notifications across logout, `_persistAccessToken` vs `logout` race, slow blocking logout, unguarded crypto/base64 casts, `PopScope`/close-lock gaps during submit, `utm_source=chatgpt.com` APK URL, dead mock classes, fixed-aspect-ratio text-scale overflow, sub-44dp touch targets |
| **Low** | 15 | Transient `inactive` lifecycle refetches, `isAuthenticated()` swallowing offline errors, encoding mojibake (`Ã¢â‚¬â€`), light-mode contrast gaps, hardcoded `'India'` / `'LIVE'` / version strings, minor dead code |
| **Total** | **55** | Across Core/Auth, Trading/Dashboard, Funds/Profile/Security, MAM/Widgets, and PAMM/Partnership |

---

## 2. Automated Verification Summary

### 2.1 Static Analysis
- Command: `flutter analyze`
- Result: **Passed — 0 errors, 0 warnings, 0 infos.**

### 2.2 Full Test Suite (`flutter test`)
- Result: **159 passed, 60 failed** (exit code `1`).
- **Breakdown of Failing Test Files (60 failures across 18 files):**

| Failures | Test File | Primary Observed Failure Modes |
|---:|---|---|
| 9 | `test/profile_page_test.dart` | Narrow-screen (`320px`) overflow & `pumpAndSettle` timeouts |
| 5 | `test/accounts_page_test.dart` | Unmocked HTTP / stale UI assertions |
| 5 | `test/mobile_back_navigation_test.dart` | Navigation / unmocked shell state |
| 5 | `test/security_center_test.dart` | Unmocked HTTP / `pumpAndSettle` timeouts |
| 4 | `test/trade_report_page_test.dart` | Stale assertions / unmocked HTTP |
| 4 | `test/security_center_biometric_test.dart` | Missing `flutter_secure_storage` mock / channel setup |
| 4 | `test/activity_page_test.dart` | Stale text expectation (`"Live \| 52132132"`) / unmocked HTTP |
| 4 | `test/funds_page_test.dart` | Unmocked HTTP / stale UI assertions |
| 3 | `test/more_profile_card_test.dart` | Stale expectations / unmocked HTTP |
| 3 | `test/internal_transfer_page_test.dart` | Unmocked HTTP / `pumpAndSettle` timeouts |
| 3 | `test/dashboard_header_test.dart` | `MissingPluginException` on `flutter_secure_storage` |
| 2 | `test/pool_analytics_navigation_test.dart` | Hardcoded `'EURUSD'` / `'MohanTest'` fixtures & unmocked `pumpAndSettle` timeout |
| 2 | `test/floating_bottom_bar_keyboard_test.dart` | Layout / keyboard inset assertions |
| 2 | `test/nav_bar_test.dart` | Navigation bar expectations |
| 2 | `test/partnership_page_test.dart` | Stale / unmocked cases |
| 1 | `test/unauthorized_logout_test.dart` | 1 case failing |
| 1 | `test/page_scroll_reset_test.dart` | Scroll reset expectation |
| 1 | `test/quick_actions_api_test.dart` | Quick actions API expectation |

---

## 3. Core, Auth, Session, Notifications & Push

### High
1. **`403` Business-Rule Denials Trigger Automatic Session Logout**
   - **Files:** `lib/services/auth_api.dart:263-275` (`AuthApi._handleUnauthorizedResponse`, invoked at lines `586-588`, `630-634`, `2335-2337`, `2533-2538`, `2631-2633`), `lib/main.dart:872-879` (`_AppShellState._handleUnauthorizedSession`)
   - **Issue:** `_handleUnauthorizedResponse` treats `401` and `403` identically (`if (statusCode != 401 && statusCode != 403) return;`), even though `AuthApi.requestWithdrawal` (`2261-2263`) acknowledges `403` is used for business-rule denials (e.g., incomplete KYC).
   - **Impact:** Any user hitting a `403` permission/KYC error on a non-exempt endpoint is immediately logged out and has their session wiped.
   - **Fix:** Trigger auto-logout only on `401` (or on `403` only when payload explicitly indicates invalid/expired session/token).

### Medium
2. **`logout()` Wipes Biometric Re-Login Credentials**
   - **Files:** `lib/services/auth_api.dart:1488-1489` (`AuthApi._performLogout`), `lib/biometric_sign_in.dart:63-68` (`BiometricSignIn.clearSessionCredentials`)
   - **Issue:** `_performLogout` calls `clearSessionCredentials()` and then immediately calls `await BiometricSignIn.instance.clearCredentials()`, deleting encrypted hardware-backed credentials on every logout or 401/403 expiry.
   - **Fix:** Keep `clearSessionCredentials()` only in `_performLogout`; clear stored biometric credentials only when the user disables biometrics or biometric login fails with `400`/`401`/`403`.

3. **Previous User's In-App Notifications Persist Across Logout**
   - **Files:** `lib/main.dart:881-901` (`_AppShellState._logoutAndReturnToEntry`), `lib/app_notifications.dart:1041-1056` (`AppNotificationCenter.resetToDefault`)
   - **Issue:** `_logoutAndReturnToEntry()` never calls `AppNotificationCenter.instance.resetToDefault()`, leaving `notificationsNotifier` and `unreadCountNotifier` populated in memory across user switches.
   - **Fix:** Call `AppNotificationCenter.instance.resetToDefault()` during logout.

4. **Race Condition Between Unawaited `_persistAccessToken()` and `logout()`**
   - **File:** `lib/services/auth_api.dart:310-316` (`_persistAccessToken`), `704-708` (`_captureSession`)
   - **Issue:** `_captureSession` calls `unawaited(_persistAccessToken())`, which writes `_accessToken` to `FlutterSecureStorage` without checking `_isLoggingOut` or `_sessionGeneration`.
   - **Fix:** Pass `expectedGeneration` into `_persistAccessToken(int expectedGeneration)` and abort if `_isLoggingOut || _sessionGeneration != expectedGeneration`.

5. **Logout Navigation Blocks on Network Calls (Up to ~27s)**
   - **Files:** `lib/main.dart:881-901` (`_logoutAndReturnToEntry`), `lib/services/auth_api.dart:1458-1501` (`_performLogout`)
   - **Issue:** Navigation to `_AppEntry` awaits native stop, `_resolveRegisteredPushToken()` (up to 2s), `notifications/push/unregister/` (25s timeout), and `GET logout/` (25s timeout).
   - **Fix:** Clear local session and navigate immediately, or cap server logout/push-unregister timeouts at 3–5s.

6. **Unguarded Casts and Crypto/Base64 Decoding in `_decryptResponseEnvelope`**
   - **File:** `lib/services/auth_api.dart:538-576` (`AuthApi._decryptResponseEnvelope`)
   - **Issue:** Direct `as String` casts and unguarded `base64Decode` / `rsa.process` / `gcm.process` / `jsonDecode` throw raw `TypeError`, `FormatException`, or `InvalidCipherTextException` on malformed envelopes.
   - **Fix:** Validate field types (`is String`) and wrap decoding/decryption in `try/catch` throwing `AuthApiException`.

7. **Silent Hardcoded Exchange Rate Fallback (`83.5`)**
   - **File:** `lib/services/auth_api.dart:2020-2039` (`AuthApi.getUsdInrRate`)
   - **Issue:** Catches all errors from both rate endpoints and silently returns `83.5` without surfacing any warning/estimated flag.
   - **Fix:** Surface an error or a flag indicating the rate is estimated/unavailable.

### Low
8. **Transient `AppLifecycleState.inactive` Restarts Monitor & Refetches Accounts** (`lib/main.dart:488-503` `_AppShellState.didChangeAppLifecycleState`) — pauses on `inactive` (system dialogs/shade) and refetches `user-trading-accounts/?fresh=true` on `resumed`. Gate pause on `AppLifecycleState.paused`.
9. **`isAuthenticated()` Swallows Offline/Network Errors as `false`** (`lib/services/auth_api.dart:1441-1443`, `lib/main.dart:197-206`) — treats `SocketException`/`TimeoutException` on startup as unauthenticated.
10. **Unguarded `_accounts.first` in `TradeReportPage` `onAccountChanged`** (`lib/main.dart:1103-1112`) — `orElse: () => _accounts.first` throws `StateError` if `_accounts` is empty; use `indexWhere` + `if (index < 0 || !mounted) return;`.
11. **`getWithdrawalInfo` Swallows All Exceptions Before Legacy Fallback** (`lib/services/auth_api.dart:2231-2243`) — catches `401`/timeouts and retries `withdraw-info/`; restrict fallback to `404`/`405`.
12. **`AppNotificationCenter.clearAll` Out-of-Sync on Partial Failure** (`lib/app_notifications.dart:1032-1039`) — sequential `deleteNotification` leaves deleted items in `notificationsNotifier.value` if a later call fails.
13. **`AppNotificationCenter.refreshFromBackend` Unconditionally Reassigns Notifier in `finally`** (`lib/app_notifications.dart:319-353`) — triggers unnecessary rebuilds even on `!hasToken` or error.
14. **`PushMessagingService.dispose()` Doesn't Reset `_initialized` & `LoginPage` Modal Callbacks Lack `mounted` Guards** (`lib/push_messaging.dart:99-103`, `lib/pages/login_page.dart:655-660, 674-680, 2183-2191, 3111-3119`) — also `_startTimer` callbacks return without cancelling the `Timer` when `!mounted`.

---

## 4. Dashboard, Accounts, Activity, Demo Accounts & Trade Reports

### Critical
15. **Hardcoded Mock Accounts & Fabricated Analytics Shown as Live Data**
    - **File:** `lib/pages/trade_pattern_analysis_page.dart:137-170, 189-308, 505, 882` (`_TradePatternAnalysisPageState._initAccounts`, `_getPatternsForCurrentSelection`)
    - **Issue:** Falls back to hardcoded sample accounts (`3503 MohanTest (PAMM Master)`, `3315`, `3311`, `3312`, `3420`) and fabricates trade counts, win rates, and P&L while labeling them *"This analysis is computed from closed trading executions"* / *"Realized Closed Alpha"*. No API fetch, loading, or error state exists.
    - **Fix:** Fetch closed positions via `AuthApi.instance.getClosedPositions`, compute duration buckets from `close_time - open_time`, and add loading/empty/error states.

16. **Hardcoded `'0.00'` Displayed Instead of Computed Closed P&L & Credit**
    - **File:** `lib/pages/trade_report_page.dart:995, 1161-1164, 1213, 1231, 1282, 1300` (`_buildHeroAccountCard`, `_buildOrderAndTotalPnLCard`)
    - **Issue:** `closedPnL` and `closedTotalPnL` are calculated and used for color (`_getPnLColor`), yet lines `1231` and `1300` display literal `'0.00'`. `Position P&L`, `Position Total P&L`, and `Total Credit (USD)` (line `995`) are also hardcoded to `'0.00'`.
    - **Fix:** Render `closedPnL.toStringAsFixed(2)`, `closedTotalPnL.toStringAsFixed(2)`, `acc.credit.toStringAsFixed(2)`, and live open P&L.

17. **Unbounded `Spacer()` Causes `RenderFlex` Layout Crash on Mobile**
    - **File:** `lib/pages/trade_pattern_analysis_page.dart:1013-1021, 1118` (`_buildGridView`, `_buildPatternCard`)
    - **Issue:** When `constraints.maxWidth < 600` (`cols == 1`), `_buildGridView` places `_buildPatternCard` inside an unbounded `Column`; line `1118` uses `const Spacer()`, throwing an unbounded flex exception on mobile.
    - **Fix:** Replace `const Spacer()` with `const SizedBox(height: 12)` when `cols == 1`.

### High
18. **Account Creation Silently Swallows API Failures & Generates Fake Credentials**
    - **Files:** `lib/pages/accounts_page.dart:1058-1117` (`_OpenLiveAccountSheetState._createAccount`), `lib/pages/demo_accounts_page.dart:472-525` (`_CreateDemoAccountSheetState._createAccount`)
    - **Issue:** Both catch all exceptions (`// Offline fallback`), synthesize fake `'34...'` logins and passwords, and show a "Created" success sheet/notification.
    - **Fix:** Surface `AuthApiException`/network errors with retry instead of creating fake local accounts.

19. **Race Condition & Swallowed Errors in Dashboard Details Loading**
    - **File:** `lib/pages/broker_screens.dart:59-66, 68-177` (`_BrokerDashboardPageState.didUpdateWidget`, `_loadDashboardDetails`)
    - **Issue:** Overlapping calls lack a request-ID guard, and per-account `.catchError` (`93`, `97`) silently turns API errors into `0` positions and empty P&L without setting `_detailsError`.
    - **Fix:** Add `_detailsRequestId` and surface fetch failures with retry.

20. **Race Condition on Account Switch in `BrokerAccountDetailsPage`**
    - **File:** `lib/pages/accounts_page.dart:2450-2568` (`_loadAccountDetails`, `_loadOpenPositions`, `_loadTradingHistory`)
    - **Issue:** Switching accounts while requests are in flight allows stale responses for the previous account to overwrite state (only `mounted` is checked).
    - **Fix:** Add a request generation counter and verify `_account.login` matches after `await`.

21. **Pull-to-Refresh in `TradeReportPage` Skips Cash Flow & Equity Curve**
    - **File:** `lib/pages/trade_report_page.dart:666-669` (`RefreshIndicator.onRefresh`)
    - **Issue:** Awaits `_loadTrades()` only; never calls `_loadReportData()`.
    - **Fix:** `await Future.wait([_loadTrades(), _loadReportData()]);`.

22. **Redundant API Reloads When Cancelling Custom Date Range**
    - **File:** `lib/pages/trade_report_page.dart:429-448` (`_selectDateRange`)
    - **Issue:** Cancelling `showDateRangePicker` (`picked == null`) still executes `_loadTrades()` and `_loadReportData()` at lines `445-448`.
    - **Fix:** Return early when `picked == null`.

### Medium
23. **Currency Parsing Bug (`'USD 1500.00'` -> `0.00`) & Hardcoded `USD`/`$`** (`lib/pages/trade_report_page.dart:265-269, 935, 962, 986, 1753`) — `_formatCurrency` only strips `'$'` and `','`, failing on `'USD 1500.00'`.
24. **Mixed-Currency Portfolio Summation Without FX Conversion & Accounting Negatives** (`lib/pages/broker_screens.dart:39-48, 186-217, 359, 529, 3347-3348`) — sums heterogeneous currencies 1:1 with `'Mixed currencies ...'` prefix, and `_number` / `_parseCurrency` ignore `(123.45)` negatives.
25. **Hardcoded Symbol Filter List in `TradeReportPage`** (`lib/pages/trade_report_page.dart:37-44`) — limits filtering to 5 static pairs instead of deriving from `_loadedTrades`.
26. **Static Placeholder `DashboardPage` & Hardcoded Demo Fallback** (`lib/pages/dashboard_page.dart:3-534`, `lib/pages/demo_accounts_page.dart:25-41, 65-66, 134`) — `DashboardPage` shows static `'—'` placeholders; `BrokerDemoAccountsPage` falls back to hardcoded `3498102` (`$10,000.00`).
27. **Negative Balance Stripping, Fake `2500.0` Fallback & `'all days sampling'` Copy** (`lib/pages/trade_pattern_analysis_page.dart:122-123, 889`) — `RegExp(r'[^\d.]')` strips `-` from negative balances.
28. **Missing `mounted` Guards at Method Entry in `BrokerTransactionsPage`** (`lib/pages/broker_screens.dart:3004, 3184, 3354, 3361, 3406, 3413, 3463, 3470`) — `setState` called without `if (!mounted) return;`.

### Low
29. **Hardcoded `'LIVE'` Badge & `'Not available'` Closed Stats in `BrokerAccountDetailsPage`** (`lib/pages/accounts_page.dart:2879, 2985, 3027`) — renders `'LIVE'` even for demo accounts.

---

## 5. Funds, Transfers, Profile, Security, Settings & Support/Legal

### High
30. **False "Preview only" Warning on Live Password Verification Modal**
    - **File:** `lib/pages/security_center_page.dart:1815-1818` (`VerifySecurityPasswordModal.build`)
    - **Issue:** `_handleVerify` calls `AuthApi.instance.verifyProfilePassword` (`1488`), yet the modal footer says `'Preview only: password verification is not connected to the authentication service.'`.
    - **Fix:** Replace with accurate CRM password verification copy.

31. **Double-Submit Bug in Profile Edit Details Modal**
    - **File:** `lib/pages/profile_page.dart:766, 781-825` (`_BrokerProfilePageState._showEditDetailsSheet`)
    - **Issue:** `_isSavingProfile` lives on `_BrokerProfilePageState` without a `StatefulBuilder` in the bottom sheet, so `setState` does not disable the modal's `ElevatedButton` or show its spinner, allowing concurrent `updatePersonalInfo` requests.
    - **Fix:** Wrap the sheet in `StatefulBuilder` (or a dedicated `StatefulWidget`).

32. **Biometric Toggle Lacks Credential Setup & Password Change Unconditionally Stores Credentials**
    - **File:** `lib/pages/security_center_page.dart:233-265, 1396-1407` (`_toggleBiometric`, `_showChangeLoginPassword`)
    - **Issue:** Enabling biometrics never verifies `hasStoredCredentials()` or prompts for password; disabling requires no auth; password change calls `rememberSessionCredentials` even when biometrics are disabled or `identifier` is empty.
    - **Fix:** Require credential setup when enabling biometrics without stored credentials, and only update stored credentials on password change if biometrics are enabled and `identifier` is non-empty.

33. **Hardcoded Mock Accounts & Misleading "Local Deposit Preview" Message on Live Funds Page**
    - **File:** `lib/pages/funds_action_dialog.dart:64-92, 267, 601, 2551-2555, 2601`
    - **Issue:** Seeds fake accounts (`3311`, `3312`, `3315`), hardcodes `'3311'` in `_buildHeroBanner` and `_DepositResponseSheet`, and displays `'This is a local deposit preview. No payment or deposit request has been sent.'` after live API calls succeed.
    - **Fix:** Initialize `_tradingAccounts` empty with loading/error states, bind to `_activeTradingAccount`, and remove preview disclaimer.

34. **Missing Minimum Deposit Enforcement & Currency-Mismatched Quick-Amount Chips**
    - **File:** `lib/pages/funds_action_dialog.dart:772-783, 2190-2209` (`_buildDepositForm`, `_submit`)
    - **Issue:** UI states `'Minimum deposit amount is Rs.1000'`, but `_submit(false)` only checks `<= 0`. With USD selected (`_currency == 0`) on method `0`, chips still show `₹ 1,000`–`₹ 1,00,000` and populate `$1000`–`$100000` USD.
    - **Fix:** Enforce currency-specific minimum deposit validation and adapt chips to the active currency.

### Medium
35. **Missing `PopScope` / Dismiss Guards During In-Flight Financial & Support Submissions** (`lib/pages/funds_action_dialog.dart:285-335, 2790-2794`, `lib/pages/internal_transfer_page.dart:213-240`, `lib/pages/support_legal_pages.dart:856-908`) — users can pop/dismiss sheets (including the `X` button on `_WithdrawConfirmationSheetState` while `_isConfirming == true`) mid-request.
36. **Missing `mounted` Checks, Max File Size Validation & Upload Concurrency Guards** (`lib/pages/funds_action_dialog.dart:825-847`, `lib/pages/profile_page.dart:228-254, 353-405`) — no 5 MB cap on manual deposit proof; no `mounted` check after `file.readAsBytes()`; `_pickAndUploadDocument` / `_pickAndSaveImage` lack busy guards.
37. **Stale Withdrawal Fee/Info & Hardcoded `$0.00` Fee in Confirmation Sheet** (`lib/pages/funds_action_dialog.dart:200-205, 1721-1724, 2364, 2832`) — switching accounts does not refresh `_withdrawalInfo`; confirmation sheet hardcodes `'Free ($0.00)'`.
38. **Internal Transfer Pull-to-Refresh Is a No-Op & Shows `"TRANSFER PREVIEW"` / `"Not verified"`** (`lib/pages/internal_transfer_page.dart:195-198, 298, 380, 709, 716`) — `_refreshData()` delays 300ms without calling `_loadLiveAccounts()`.
39. **Password Change & Account Closure Lack Loading/Double-Submit Guards & Leak Raw Errors** (`lib/pages/security_center_page.dart:1388-1419, 3057-3080`) — raw `error.toString()` shown in snackbars.
40. **Hardcoded `'Verified'` Badge on More Page & Non-Persisted Profile Banner/Avatar Theme** (`lib/pages/more_page.dart:337, 450-464`, `lib/pages/profile_page.dart:454-485, 620-624, 1013-1025`).
41. **Dead Mock Classes (~520 lines) & Raw Error Exposure in Support Tickets** (`lib/pages/support_legal_pages.dart:26, 269-787, 843, 975, 1082`) — `_MockTicketDetailsPage` and `_TicketRequestSheet` are dead code; live ticket errors show `$e`.
42. **Suspicious `utm_source=chatgpt.com` Parameter in MT5 APK URL** (`lib/pages/download_center_page.dart:3-4` `_mt5AndroidApkUrl`).

### Low
43. **Encoding Mojibake in Payment Methods Detail Row** (`lib/pages/profile_page.dart:2803`) — renders `'Ã¢â‚¬â€ '` instead of `'—'`.
44. **Dark-Mode Contrast Bugs in Profile Bottom Sheets** (`lib/pages/profile_page.dart:435-446, 540-599, 691-709, 3607-3654`) — hardcoded `_profileText` / `_profileCard` ignore dark mode.
45. **Hardcoded App Version `'V 2.20.0 (g)'` & Unused Parameters in Settings** (`lib/pages/settings_page.dart:7-15, 102, 109`).
46. **Static Mock Fallback in Security Center Subpage** (`lib/pages/security_center_page.dart:2472-2620, 2824-2845`).

---

## 6. MAM Module & Shared Widgets

### Critical
47. **Mock Data & Unimplemented Invest Flow in `MamAvailablePage`**
    - **File:** `lib/pages/mam_available_page.dart:188-249, 491-506, 1075-1086, 1130, 1247-1256, 1567-1571`
    - **Issue:** Hardcodes 4 mock pools, fake metrics (`+23.2%`, `80.7%`), fake MT5 accounts, and only mutates memory on invest with no API call. (Appears superseded by `MamPage` tab 2 with no callers in `lib/`.)
    - **Fix:** Delete unused `MamAvailablePage` or wire to `AuthApi`.

### High
48. **Unimplemented Status Toggle & Optimistic Balance Mutation in `MamManagerPage`** (`lib/pages/mam_manager_page.dart:362, 384, 1371-1378, 1389-1396, 1401-1406`) — unused in `lib/`, flips status locally without `setMamTradingEnabled`, and mutates balances optimistically.
49. **Hardcoded Market Quotes & No-Op Tap in `MarketSearchBottomSheet`** (`lib/widgets/app_header.dart:646-742, 1055-1059`) — 10 static quotes; tapping shows a toast without navigating.
50. **Missing `ctx.mounted` Checks Before `setModalState` in `MamMasterNodeWorkspace`** (`lib/widgets/mam_master_node_workspace.dart:409-413, 557-563`) — catch blocks in `_openSecuritySettingsSheet` and `_openRiskSettingsSheet` throw `setState() called after dispose()` if modal is dismissed mid-request.
51. **Silent Fallback to Stale `_factor` on Invalid Multiplier Input** (`lib/widgets/mam_modals.dart:1568-1582, 1946-1953`) — invalid/empty input in `_EditCopyMultipliersModalState._deploy` silently submits the previous `_factor`.
52. **Missing Amount Validation in `_InvestInMamModalState`** (`lib/pages/mam_available_page.dart:1567-1571`) — `double.tryParse(...) ?? 1000.0` allows `<= 0` and falls back to `1000.0` on invalid text.

### Medium
53. **Dead Code & Broken `MamManagerProfileData.fromPool` Parser** (`lib/widgets/mam_modals.dart:102-127, 1067-1504, 2239`; `lib/pages/mam_page.dart:107-137, 339, 342, 2497, 2545, 4174-4608`; `lib/pages/mam_investor_page.dart:115-117, 141-171`) — `fromPool` accesses non-existent dynamic properties on `AvailableMamPool` and catches `NoSuchMethodError` silently; `_CreateMamMasterSheet` and `InvestInManagerModal` are dead code.
54. **Unchecked `tileContext.mounted` & Ephemeral Expansion State in `_openManageInvestorsSheet`** (`lib/widgets/mam_master_node_workspace.dart:664-745`).
55. **Missing Tab-2 Load in `MamPageState.didUpdateWidget` & Concurrent `_loadMamAccounts` Race** (`lib/pages/mam_page.dart:402-409, 1856-1916`).
56. **Optimistic Balance Mutation Without `mounted` Guard in `MamInvestorPage`** (`lib/pages/mam_investor_page.dart:1349-1353, 1368-1372`).
57. **Missing 8-Char Minimum Password Check in `_InvestMamPasswordSheetState._submit`** (`lib/pages/mam_page.dart:3875-3890`).
58. **Silent Error Swallowing Leaving Blank Cards / Zeroed Wallet** (`lib/pages/mam_investor_page.dart:276-309, 1094-1178`, `lib/widgets/mam_master_node_workspace.dart:196-198`).
59. **Horizontal `RenderFlex` Overflow Risks on Narrow Screens** (`lib/widgets/mam_master_node_workspace.dart:1534-1556, 2250-2277`, `lib/pages/mam_investor_page.dart:782-861`, `lib/widgets/pool_trades_modal.dart:636-663`).

### Low
60. **Bare `CircularProgressIndicator` Instead of `AppSkeletonizer`** (`lib/pages/mam_page.dart:1983-1987`, `lib/widgets/pool_trades_modal.dart:437-438`), **hardcoded `#94A3B8` in `_metricCell`** (`lib/widgets/mam_master_node_workspace.dart:2155`), **identical ternary branches in `NotificationCenterBottomSheet`** (`lib/widgets/app_header.dart:1495-1497`), and **unused `SingleTickerProviderStateMixin`** (`lib/widgets/app_copy_button.dart:94`).

---

## 7. PAMM & Partnership Modules

### High
61. **Silent Error Swallowing in Partnership Sub-Pages**
    - **Files:** `lib/pages/partnership/pages/broker_client_tree_page.dart:42-60`, `lib/pages/partnership/pages/broker_commission_ledger_page.dart:120-138`, `lib/pages/partnership/widgets/account_detail_sheet.dart:75-92`
    - **Issue:** Catch blocks clear `_loading = false` without surfacing any error state, causing failed network requests to look like empty trees/ledgers or `$0.00` balances.
    - **Fix:** Store `_loadError`, add a request generation counter, and render an inline retry banner.

### Medium
62. **Raw Exception Interpolation in Partnership Error Toasts** (`lib/pages/partnership/pages/broker_commission_withdrawal_page.dart:164`, `lib/pages/partnership/widgets/partnership_modals.dart:187`, `lib/pages/partnership/widgets/client_registration_dialog.dart:69`) — shows raw `$e` instead of `AuthApiException.message`.
63. **Missing `isError: true` & Concurrency Guard in `PammPageState._toggleManagedPool`** (`lib/pages/pamm_page.dart:327-395`) — error toasts at lines `361` and `386` omit `isError: true`, and concurrent toggles are not guarded.
64. **Missing `PopScope` & Close-Button Lock in `ClientRegistrationDialog`** (`lib/pages/partnership/widgets/client_registration_dialog.dart:80-105`).
65. **Synthetic `PammPool` Defaults to `'Open'` When Opening Investment Details Before Available Tab Loads** (`lib/pages/pamm_page.dart:405-431`) — if user jumps from tab `0` to tab `2` and taps `Details` before tab `1` loads, a closed pool defaults to `'Open'`.
66. **Sub-44dp Touch Targets Across PAMM & Partnership Controls** (`lib/pages/pamm/widgets/pamm_pool_cards.dart:158-168`, `pamm_detail_views.dart:432`, `pamm_available_detail_view.dart:431`, `partnership_dashboard_view.dart:130-150, 180-203, 315-316, 346-347`, `leaderboard_card.dart:276, 292-293`, `broker_referral_studio_page.dart:558, 575-576`, `broker_client_tree_page.dart:695-696, 720-721, 760-761`, `client_accounts_sheet.dart:194-195, 297-298`).
67. **Fixed `childAspectRatio` Grids Risk Text-Scale Overflow** (`lib/pages/partnership/widgets/partnership_dashboard_view.dart:564-571`, `partnership_application_view.dart:779-787`) — clip/overflow at `textScaleFactor >= 1.3`.

### Low
68. **Terms Checkbox Mutable While Submitting in `showIbTermsModal`** (`lib/pages/partnership/widgets/partnership_modals.dart:449-474`).
69. **Missing Comma-Stripping `parseDouble` & Generation Guard in `BrokerCommissionWithdrawalPage`** (`lib/pages/partnership/pages/broker_commission_withdrawal_page.dart:63-127, 137, 173`).
70. **Inconsistent `status == 'Open'` vs `status != 'Closed'` Checks Across PAMM** (`pamm_page.dart`, `pamm_pool_cards.dart`, `pamm_detail_views.dart`, `pamm_available_detail_view.dart`) — add `bool get isOpen => status == 'Open';` on `PammPool`.
71. **Case-Sensitive Role/Status Checks & Demo Month Mismatch** (`partnership_models.dart:359-366, 738-741`, `broker_referral_studio_page.dart:50-51`, `pamm_withdraw_dialog.dart:87, 89`).
72. **Hardcoded `'India'` Default Country in `ClientRegistrationDialog`** (`lib/pages/partnership/widgets/client_registration_dialog.dart:24`).
73. **Low-Contrast Amber Text (`#F59E0B`) in Light Mode** (`partnership_application_view.dart:210, 218`, `partnership_dashboard_view.dart:118, 124`).
74. **Interactive Form Controls During Skeleton Loading in `BrokerCommissionWithdrawalPage`** (`lib/pages/partnership/pages/broker_commission_withdrawal_page.dart:212-395`) — wrap in `IgnorePointer(ignoring: _loading)`.

---

## 8. Positive Engineering Strengths Observed

- **Client-Side Cryptography (`lib/services/auth_api.dart`):** Login payloads use `AES-256-GCM` + `RSA-OAEP-SHA256`; response keypairs (2048-bit RSA) generate off the UI thread via `Isolate.run` with key rotation; `> 50KB` JSON decodes in background isolates.
- **Secure Storage & Legacy Migration (`lib/services/auth_api.dart`, `lib/biometric_sign_in.dart`):** Hardware-backed `FlutterSecureStorage` with `KeychainAccessibility.unlocked_this_device` and one-time migration from `SharedPreferences`.
- **Idempotency & Concurrency Discipline (`AuthApi`, `PammPage`, `BrokerPartnershipPage`, `BrokerTransactionsPage`, `TradeReportPage`):** Persisted 256-bit `Idempotency-Key` on internal transfers; sequence/generation guards prevent stale async overwrites; `MamInvestorLivePositionsPage` and `TradeReportPage` guard division-by-zero and clean up timers/controllers.
- **Server-as-Source-of-Truth in `InternalTransferPage` & PAMM/Partnership:** Refreshes live accounts before showing transfer receipts; PAMM and Partnership use resilient JSON unwrapping, `PammSkeletonizer`/`PartnershipSkeletonizer`, and KYC-gated withdrawals.

---

## 9. Prioritized Remediation Roadmap

1. **P0 — Security, Data Integrity & Crashes (Fix Immediately):**
   - Restrict auto-logout in `AuthApi._handleUnauthorizedResponse` to `401` (or explicit token-invalid `403`), and stop wiping biometric credentials in `_performLogout` (#1, #2).
   - Fix `TradePatternAnalysisPage` mobile `Spacer()` crash & fabricated analytics (#15, #17).
   - Fix `TradeReportPage` hardcoded `'0.00'` P&L/Credit and currency parsing (#16, #23).
   - Remove hardcoded mock accounts (`3311`/`3312`/`3315`) and `"local deposit preview"` copy on `BrokerFundsPage` (#33, #34).
   - Fix `ProfilePage` edit sheet double-submit (`StatefulBuilder`) and `SecurityCenterPage` `"Preview only"` copy + biometric toggle validation (#30, #31, #32).
2. **P1 — Race Conditions, Error Surfacing & Lifecycle Safety:**
   - Guard `_persistAccessToken` against `logout()`, reset `AppNotificationCenter` on logout, and make logout navigation non-blocking (#3, #4, #5).
   - Stop swallowing account-creation failures in `BrokerAccountsPage` / `BrokerDemoAccountsPage` (#18) and Partnership sub-page errors (#61).
   - Add request-generation & `mounted` guards in `BrokerDashboardPage`, `BrokerAccountDetailsPage`, `BrokerTransactionsPage`, `MamMasterNodeWorkspace`, and `PammPage` (#19, #20, #28, #50, #63, #65).
   - Enforce `PopScope` / close locks during in-flight financial/support submissions (#35, #64) and clean up `utm_source=chatgpt.com` APK URL (#42).
3. **P2 — Dead Code Removal, UX Polish & Test Suite Repair:**
   - Remove unused legacy pages/classes (`MamAvailablePage`, `MamManagerPage`, `_MockTicketDetailsPage`, `_TicketRequestSheet`, `_CreateMamMasterSheet`, `InvestInManagerModal`, `DashboardPage` placeholder).
   - Enforce 44dp+ touch targets, replace fixed-`childAspectRatio` grids, fix light-mode contrast and mojibake (`Ã¢â‚¬â€`).
   - Update/mock the 18 failing test files (`60` failing tests) to eliminate `MissingPluginException` and unmocked HTTP timeouts so CI runs 100% green.


---

## 10. Major Issues Checklist (Critical & High)

### Critical Issues
- [ ] **#15** (`lib/pages/trade_pattern_analysis_page.dart:137-170, 189-308, 505, 882`) — Hardcoded mock accounts (`3503`, `3315`, `3311`, `3312`, `3420`) and fabricated trade analytics presented as live realized data.
- [ ] **#16** (`lib/pages/trade_report_page.dart:995, 1161-1164, 1213, 1231, 1282, 1300`) — Hardcoded `'0.00'` displayed instead of computed `closedPnL`, `closedTotalPnL`, `acc.credit`, and open `Position P&L`.
- [ ] **#17** (`lib/pages/trade_pattern_analysis_page.dart:1013-1021, 1118`) — Unbounded `Spacer()` inside single-column mobile layout causes `RenderFlex` crash when `constraints.maxWidth < 600`.
- [ ] **#47** (`lib/pages/mam_available_page.dart:188-249, 491-506, 1075-1086, 1130, 1247-1256, 1567-1571`) — Unused legacy screen with hardcoded mock pools, fake metrics (`+23.2%`, `80.7%`), and unpersisted in-memory invest action.

### High Issues
- [ ] **#1** (`lib/services/auth_api.dart:263-275`, `lib/main.dart:872-879`) — `403` business-rule denials (e.g., KYC/permission errors) trigger full automatic session logout and wipe credentials.
- [ ] **#18** (`lib/pages/accounts_page.dart:1058-1117`, `lib/pages/demo_accounts_page.dart:472-525`) — Live and demo account creation silently swallow API errors and generate fake local `34...` logins/passwords.
- [ ] **#19** (`lib/pages/broker_screens.dart:59-66, 68-177`) — Dashboard details loading lacks a request-ID guard (race condition) and swallows per-account errors into `0` open positions.
- [ ] **#20** (`lib/pages/accounts_page.dart:2450-2568`) — `BrokerAccountDetailsPage` lacks a request-generation guard when switching accounts mid-flight.
- [ ] **#21** (`lib/pages/trade_report_page.dart:666-669`) — Pull-to-refresh only awaits `_loadTrades()` and skips `_loadReportData()` (Cash Flow & Equity Curve).
- [ ] **#22** (`lib/pages/trade_report_page.dart:429-448`) — Cancelling `Custom Range...` date picker (`picked == null`) still triggers redundant API reloads.
- [ ] **#30** (`lib/pages/security_center_page.dart:1815-1818`) — Live password verification modal displays false `'Preview only: password verification is not connected to the authentication service.'` warning.
- [ ] **#31** (`lib/pages/profile_page.dart:766, 781-825`) — Double-submit bug in Profile Edit Details bottom sheet (`_isSavingProfile` does not rebuild the modal button).
- [ ] **#32** (`lib/pages/security_center_page.dart:233-265, 1396-1407`) — Enabling/disabling biometrics lacks credential/auth validation, and password change stores biometric credentials even when biometrics are disabled.
- [ ] **#33** (`lib/pages/funds_action_dialog.dart:64-92, 267, 601, 2551-2555, 2601`) — Live `BrokerFundsPage` seeds mock accounts (`3311`, `3312`, `3315`), hardcodes `'3311'`, and shows `'This is a local deposit preview...'` after live API submissions.
- [ ] **#34** (`lib/pages/funds_action_dialog.dart:772-783, 2190-2209`) — Missing minimum deposit enforcement (`Rs.1000`) in `_submit` and USD/INR-mismatched quick-amount chips.
- [ ] **#48** (`lib/pages/mam_manager_page.dart:362, 384, 1371-1378, 1389-1396, 1401-1406`) — Unused legacy screen flips master status locally without API call and mutates balances optimistically.
- [ ] **#49** (`lib/widgets/app_header.dart:646-742, 1055-1059`) — `MarketSearchBottomSheet` uses 10 hardcoded static quotes and tapping a symbol is a no-op toast.
- [ ] **#50** (`lib/widgets/mam_master_node_workspace.dart:409-413, 557-563`) — Missing `ctx.mounted` checks in `catch` blocks before calling `setModalState` in Security/Risk settings sheets.
- [ ] **#51** (`lib/widgets/mam_modals.dart:1568-1582, 1946-1953`) — `_EditCopyMultipliersModalState._deploy` silently falls back to stale `_factor` when input is empty or `<= 0`.
- [ ] **#52** (`lib/pages/mam_available_page.dart:1567-1571`) — `_InvestInMamModalState` allows `<= 0` amounts and falls back to `1000.0` on invalid input.
- [ ] **#61** (`lib/pages/partnership/pages/broker_client_tree_page.dart:42-60`, `broker_commission_ledger_page.dart:120-138`, `account_detail_sheet.dart:75-92`) — Silent error swallowing in Partnership sub-pages turns API failures into misleading empty states or `$0.00`.

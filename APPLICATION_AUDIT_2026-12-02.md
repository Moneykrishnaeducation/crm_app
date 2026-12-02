# VTIndex CRM Application Audit â€” Re-audit

**Audit date:** 2026-12-02
**Scope:** UI/UX and interaction feedback, navigation, financial/MAM workflows, authentication and session handling, accessibility, mobile platform configuration, CI and release readiness.
**Method:** Fresh source/config review, `flutter analyze`, and full `flutter test`. This audit did not call live services, build/sign a release, run on a physical device/browser, use a screen reader, or perform penetration testing.

## Executive summary

The previous roundâ€™s fixes remain present. The dashboard uses account data and offers Refresh/Open accounts when empty; quick actions have haptic feedback; ticket detail controls have accessible labels; the Download Center CTA wraps at narrow widths; and the formerly stale widget assertions have been brought in line with the current UI.

Fresh review found additional release and data-integrity risks. The active MAM route has investment actions backed by a client API call, so the earlier reportâ€™s claim that the live MAM investment action was disabled was mis-scoped to an unused legacy widget. However, the MAM master-creation UI can show â€œDailyâ€ while sending `weekly`, and investor-fetch failures can leave zero/incomplete investor and AUM figures looking authoritative. The iOS project still uses an example bundle identifier and has no checked-in Firebase/APNs configuration. A ticket-creation close button is unnamed for assistive technology.

Validation is green: `flutter analyze` found no issues; the full Flutter suite passed **242 tests with 0 failures**.

## Findings

### RE-AUDIT-01 â€” MAM payout choice can disagree with the submitted payout period

**Priority:** P1 â€” High; financial workflow correctness
**Evidence:** `lib/widgets/mam_modals.dart:245-251,275-284`; `lib/services/auth_api.dart:1942-1968`

The master-creation form includes a `Daily` selection, but maps it to `weekly` in the API request. The locally created master then uses the selected text (`daily`) for its displayed payout value. The user can therefore see Daily selected and confirmed while the client submits Weekly.

**Recommended action:** Send the selected period when the backend supports it. If the server only supports weekly, remove or relabel the Daily option and show the server-supported period in the confirmation state. Verify allowed enum values against the backend contract.

### RE-AUDIT-02 â€” MAM investor-fetch failures can appear as complete totals

**Priority:** P2 â€” Medium; financial data integrity
**Evidence:** `lib/pages/mam_page.dart:1918-1934,1969-1992`

The MAM master loader initializes each master with zero investors and AUM equal to the master balance. If fetching that masterâ€™s investors fails, it logs the error and returns those defaults without marking the row or total as partial. The screen can present incomplete investor counts and AUM as final values.

**Recommended action:** Track investor-load status per master. Show an unavailable/partial state or warning, and avoid presenting the fallback AUM as a complete investor-inclusive total.

### RE-AUDIT-03 â€” iOS bundle identifier is still the Flutter example value

**Priority:** P1 if iOS distribution is planned; release blocker until confirmed
**Evidence:** `ios/Runner.xcodeproj/project.pbxproj:386,567,589`; Android uses `com.vtindex.crm` in `android/app/build.gradle.kts:26`

The iOS Runner target is configured as `com.example.crmApp`. That is a placeholder identity and does not match the Android application ID. Store provisioning, push registration, and app identity cannot be assumed to work with this value.

**Recommended action:** Confirm the registered iOS bundle ID, align every Runner build configuration and associated Firebase/APNs provisioning with it, and validate a signed archive before distribution.

### RE-AUDIT-04 â€” iOS Firebase/APNs push configuration is absent from the checkout

**Priority:** P2 â€” Medium; iOS feature readiness
**Evidence:** `lib/push_messaging.dart:53-68`; `ios/Runner/Info.plist:56-60`; `ios/Runner.xcodeproj/project.pbxproj`

The repository has remote-notification background mode but no `ios/Runner/GoogleService-Info.plist`, Runner entitlements file, `aps-environment`, or Xcode Push Notifications capability found in this audit. The CI iOS job only compiles an unsigned debug app and does not provide these files. APNs registration and delivery are therefore not established for iOS.

**Recommended action:** Add the correct environment-specific Firebase/APNs provisioning through the projectâ€™s secure configuration process, enable the Xcode Push Notifications capability and entitlements, and verify on a provisioned device. Do not commit private Firebase configuration if repository policy keeps it external.

### RE-AUDIT-05 â€” Legacy biometric password cleanup is deferred after logout

**Priority:** P2 â€” Medium; legacy credential hygiene
**Evidence:** `lib/biometric_sign_in.dart:57,77-84`; `lib/services/auth_api.dart:1556`; `lib/pages/login_page.dart:176-182`

Current biometric sign-in uses a device signing key and does not save/replay an account password. However, `clearSessionCredentials()` is an empty compatibility method, and logout calls it instead of deleting the legacy secure-storage keys. Those old keys are removed when LoginPage initializes; if the app is terminated before that screen loads, they can remain stored after logout.

**Recommended action:** Await `clearCredentials()` from the logout cleanup path so legacy identifier/password entries are removed at sign-out, independent of whether LoginPage is mounted.

### RE-AUDIT-06 â€” Create-ticket modal close control has no accessible name

**Priority:** P2 â€” Medium; accessibility
**Evidence:** `lib/pages/support_legal_pages.dart:420`

The create-ticket modalâ€™s close button is an icon-only `IconButton` without a tooltip or explicit semantic label. Ticket detail refresh, attachment, and reply controls have been improved, but this separate modal control remains unnamed.

**Recommended action:** Add a descriptive tooltip and accessible label such as â€œClose create support ticket.â€

### RE-AUDIT-07 â€” Ticket reply target is 44Ã—44 logical pixels

**Priority:** P3 â€” Low; touch target polish
**Evidence:** `lib/pages/support_legal_pages.dart:722-726`

The send-reply control has explicit semantics but is constrained to 44Ã—44, smaller than the appâ€™s 48-pixel target used in other key controls.

**Recommended action:** Increase its hit target to at least 48Ã—48 while preserving the visual icon size and spacing.

### RE-AUDIT-08 â€” Search-index workflow writes generated changes directly to `main`

**Priority:** P2 â€” Medium; CI/change-control integrity
**Evidence:** `.github/workflows/update-app-search-index.yml:3-11,23-35`

On matching pushes to `main`, this workflow has `contents: write`, regenerates the search index, commits changes, and pushes directly to the branch. The primary CI workflow does not independently check that the generated index is current.

**Recommended action:** Generate/check the index in pull-request CI and fail on drift, or open a bot pull request for generated changes instead of pushing directly to `main`.

## Reconciliation with the previous audit

- **MAM investment availability:** The earlier APP-01 finding described `MamAvailablePage`, which has no production callsite. The production route in `lib/main.dart:1577` opens `MamPage(initialTab: 2)`. That screen exposes `Invest in this MAM` actions (`lib/pages/mam_page.dart:3047,3548,3799`) that call `_investInManager` and `AuthApi.createMamInvestment` (`lib/pages/mam_page.dart:2658-2674`, `lib/services/auth_api.dart:1992`). The client route exists; the live server outcome was not verified.
- **Dashboard preview:** The earlier APP-02 finding was stale. The current dashboard renders account data or a no-account state with Refresh/Open accounts (`lib/pages/broker_screens.dart:263-307,414-459`).
- **Support ticket detail accessibility:** Refresh, attachment, removal, and send controls now have descriptive tooltips/semantics (`lib/pages/support_legal_pages.dart:598-730`). The separate create-ticket modal close control remains open as RE-AUDIT-06.
- **Haptics and narrow-width layout:** Quick-action selection haptics remain in place (`lib/pages/broker_screens.dart:1438-1464`), and the Download Center CTA remains responsive at narrow widths (`lib/pages/download_center_page.dart:520-534`).
- **CI duplication:** The quality workflow is manual-dispatch only, while `flutter-ci.yml` runs automatic analysis/tests and Android/iOS compile checks.

## Positive findings

- Biometric login is challenge/signature based and does not persist reusable account credentials (`lib/biometric_sign_in.dart`, `lib/services/auth_api.dart`).
- Transfer requests use durable idempotency keys, and MAM settlement prevents duplicate concurrent submissions and requires a positive pending amount.
- Analytics and account empty states avoid inventing live balances or performance results.
- Android release signing inputs are required, release shrinking is enabled, and cleartext traffic is denied by default (`android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/network_security_config.xml`).
- CI runs analysis/tests, Android debug build, and unsigned iOS compilation. The quality workflow no longer duplicates automatic test jobs.

## Validation record

| Check | Result |
|---|---|
| `flutter analyze` | Passed â€” no issues found |
| `flutter test` | Passed â€” 242 passed, 0 failed |
| `git diff --check` | Passed; working tree was clean before this report refresh |
| Android/iOS signed release build | Not run |
| Live backend and financial endpoint behavior | Not exercised |
| Physical device, browser, biometric prompt, APNs delivery, screen reader | Not exercised |
| Penetration/security testing | Not performed |

## Audit roles

- **Planner:** split the audit into UI/UX, feature/security, and platform/quality scopes.
- **UI/UX reviewer:** rechecked prior interaction fixes and found the unnamed create-ticket close button and 44Ã—44 send target.
- **Feature/security reviewer:** corrected the MAM route scope and found the payout mismatch, partial investor totals, and deferred legacy credential cleanup.
- **Platform/quality reviewer:** found the iOS identity/push provisioning gaps and direct-to-main search-index workflow.
- **Parent validation:** reran `flutter analyze` and the full test suite; both passed as recorded above.
- **Final reviewer:** confirmed findings and citations; no blocking corrections.

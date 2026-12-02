# VTIndex CRM Application Audit and Fix Record

**Audit date:** 2026-12-02  
**Scope:** Flutter UI/UX and touch interactions, navigation and feature flows, accessibility affordances, security-sensitive behavior, CI configuration, and automated validation.  
**Method:** Source/config review, focused widget tests, full Flutter test suite, and static analysis. No live service request, signed production build, device/browser session, screen-reader session, or penetration test was performed.

## Executive summary

The audited issues were addressed or reconciled with the current implementation. The MAM investment affordance is now visibly disabled until an allocation service exists; ticket composer controls expose descriptive names; touch feedback is consistent for quick actions; and the Download Center CTA fits a narrow viewport. Tests that had drifted from current labels and test setup were updated without removing the underlying behavior checks.

The dashboard preview finding from the initial audit was stale against the current checkout. The dashboard uses live account data when available and provides Refresh and Open accounts actions when no trading accounts are available.

Final validation: `flutter analyze` reports no issues, and `flutter test` passes **242 tests with 0 failures**. Device-level and live-backend behavior remains outside this validation.

## Findings and resolution

### APP-01 — MAM investment action was an unavailable flow

**Priority:** P1 — High user impact  
**Status:** Resolved by disabling the unsupported action  
**Evidence:** `lib/pages/mam_available_page.dart:911-920`, `lib/widgets/mam_modals.dart:1037-1074`

The pool card and manager profile now show an unavailable state, explain that the live allocation service is not connected, and do not invoke an investment callback. This keeps an unfinished financial action from appearing executable. No allocation endpoint or success path was invented.

**Remaining product capability:** MAM allocation itself remains unavailable until the server endpoint is implemented.

### APP-02 — Dashboard portfolio overview was reported as preview-only

**Priority:** P2 — Medium  
**Status:** Closed; finding was stale for the current checkout  
**Evidence:** `lib/pages/broker_screens.dart:263-307,414-459`

The current dashboard displays live account summary/performance when accounts are available. Its empty-account state offers Refresh and Open accounts actions. It does not render the “PREVIEW DATA” surface described by the initial audit.

### APP-03 — Support ticket actions lacked accessible names

**Priority:** P2 — Medium  
**Status:** Resolved  
**Evidence:** `lib/pages/support_legal_pages.dart:598-602,704-730`

Refresh, remove attachment, and attach-file controls now expose descriptive tooltips. Send reply has a tooltip and explicit button semantics, including disabled/busy state labels.

### APP-04 — Quick-action haptic feedback was inconsistent

**Priority:** P3 — Low  
**Status:** Resolved  
**Evidence:** `lib/pages/broker_screens.dart:1438-1464`

`_QuickActionItem` now triggers the shared selection haptic immediately before its callback.

### APP-05 — Widget tests asserted stale UI contracts and missed a narrow-screen overflow

**Priority:** P1 — High release confidence risk  
**Status:** Resolved for the observed baseline  
**Evidence:** Test updates in `test/activity_page_test.dart`, `test/dashboard_header_test.dart`, `test/dashboard_markets_quick_trade_test.dart`, `test/download_center_page_test.dart`, `test/mobile_back_navigation_test.dart`, and `test/settings_page_test.dart`; responsive fix in `lib/pages/download_center_page.dart:520-534`.

The tests now use current account labels, “Demo Trade,” search/settings copy, and the generic download confirmation flow. The Download Center test mounts the embedded page under a `Scaffold` and uses bounded pumps for the active spinner. A real 320px CTA overflow was fixed by allowing its label to wrap.

The header integration test now seeds a deterministic empty-account response and verifies the empty state’s Open accounts action, while retaining header, quick-action, market, support, and profile-navigation assertions.

### APP-06 — Analyzer reported an informational lint

**Priority:** P3 — Low  
**Status:** Resolved; final analyzer is clean  
**Evidence:** `lib/pages/support_legal_pages.dart:56`; unused declarations removed from `lib/main.dart`.

String interpolation replaced the concatenated date label. The final analyzer also identified two unused constants, which were removed.

### APP-07 — Automated coverage did not establish live-service/device behavior, and CI repeated jobs

**Priority:** P2 — Medium assurance gap  
**Status:** CI duplication reduced; platform assurance remains unverified  
**Evidence:** `.github/workflows/flutter-ci.yml`, `.github/workflows/flutter-quality.yml`

The quality workflow now runs on manual dispatch; the CI workflow retains automatic analysis/tests plus Android debug and unsigned iOS compilation on pushes and pull requests. This removes duplicate automatic analysis/test runs while preserving manual quality reruns.

Live backend compatibility, signed store builds, on-device biometrics/notifications, browser use, and screen-reader behavior were not exercised in this audit.

## Positive findings

- Biometric sign-in uses a device-protected signing key and server challenge; the implementation does not retain a reusable account password (`lib/biometric_sign_in.dart`, `lib/services/auth_api.dart`).
- Dashboard empty states and the trade analytics surfaces avoid presenting fabricated account/performance data.
- Shared haptics, ripple/hover styling, semantic labels in key controls, and `AppCopyButton` success feedback provide a useful interaction foundation.
- Android release signing requirements and cleartext defaults are present in `android/app/build.gradle.kts` and `android/app/src/main/AndroidManifest.xml`.

## Final validation

| Check | Result |
|---|---|
| `flutter analyze` | Passed — no issues found |
| `flutter test` | Passed — 242 passed, 0 failed |
| Focused repaired suites | Passed — Activity, dashboard/header, quick-trade, Download Center, navigation, and Settings checks; dashboard-header tests passed after the final fixture adjustment |
| `git diff --check` | Passed |
| Android/iOS build | Not run during this fix pass |
| Live backend/device/accessibility testing | Not performed |

## Agents and deliverables

- **Planner:** grouped findings into P1/P2/P3 ownership and set validation boundaries; no files changed.
- **P1 implementation and test triage:** disabled unsupported MAM investment controls, added a disabled-state widget test, and updated stale test fixtures/assertions in the six files listed above.
- **P2 implementation:** added support-control labels, removed duplicate automatic CI work, and fixed the Download Center narrow-width overflow.
- **P3 implementation:** added quick-action haptics and removed unused constants reported by the final analyzer.
- **Reviewer:** independently reviewed the implementation and confirmed the dashboard finding was already resolved in current source; no blocking implementation issues were found.

## Historical audit reconciliation

Earlier reports described password replay in biometric sign-in and widespread direct generic haptic usage. Those findings do not describe the current code. The Nov 30 test count and Dec 1 claimed clean test result were replaced by the fresh final result above.

# VTIndex CRM Application Audit

**Audit date:** 2026-11-28  
**Scope:** Current Flutter client source, Android release/network configuration, and the repository's Flutter test suite.  
**Basis:** Code inspection, cross-check of the existing audit documents, `flutter analyze`, and a full `flutter test` run.  
**Worktree note:** This audit reflects the current working tree, including uncommitted Security Center changes.

## Executive summary

- `flutter analyze` completed with **no issues**.
- `flutter test` completed with **157 passing and 57 failing tests** (exit code 1). Failures include stale widget expectations and `pumpAndSettle` timeouts; they require individual triage.
- Five high-priority findings remain around password re-verification, MAM status synchronization, recoverable biometric credentials, Android release signing, and test reliability.
- The previous audit's MAM settlement-dialog race and main-thread RSA key-generation findings are no longer present in the inspected code.

This is a client-side code audit, not a penetration test. Backend implementation and production behavior were not independently inspected. iOS release configuration was not reviewed.

## Findings

### APP-01 — Security Center accepts any non-empty password as verification

**Priority:** P1 — High  
**Evidence:** [`security_center_page.dart`](./lib/pages/security_center_page.dart#L1466-L1474); [`auth_api.dart`](./lib/services/auth_api.dart#L1558-L1563)

The Security Center verification modal checks only that the entered password is non-empty, then returns success. It does not call the existing `AuthApi.verifyProfilePassword` endpoint. A user with an active session can therefore pass this client-side gate with an arbitrary string and open the protected page.

**Impact:** Password re-verification does not provide the intended protection for security settings and device-management actions.

**Recommended action:** Call the server-side verification endpoint and dismiss the modal only after a successful response. Display the server error on failure; do not treat local non-empty validation as authentication.

### APP-02 — MAM trading status is inferred instead of confirmed

**Priority:** P1 — High  
**Evidence:** [`mam_master_node_workspace.dart`](./lib/widgets/mam_master_node_workspace.dart#L206-L230)

After `setMamTradingEnabled` returns successfully, the client flips `_master.status` based on the requested action. It displays the response message but does not check an authoritative returned status or refresh the account state.

**Impact:** If the service returns HTTP success while declining or not applying the requested state, the UI can report trading as paused or active incorrectly.

**Recommended action:** Parse the server's canonical status and update the UI from that value, or reload the status after the request. Treat an unconfirmed response as an error rather than showing success.

### APP-03 — Biometric sign-in stores a replayable account password

**Priority:** P1 — High  
**Evidence:** [`biometric_sign_in.dart`](./lib/biometric_sign_in.dart#L72-L94)

The app writes the login identifier and raw password to `FlutterSecureStorage`, then reads and replays those credentials for biometric sign-in. Platform secure storage protects data at rest, but the app still retains a reusable account password on the device.

**Impact:** A compromised device or app runtime can expose credentials with full account access. Password changes made elsewhere can also leave the stored credential stale.

**Recommended action:** Plan a server-supported biometric token or challenge-response flow that does not retain the account password. Until then, document the residual risk and ensure password-change and logout paths keep stored credentials consistent.

### APP-04 — Android release builds use the debug signing key

**Priority:** P1 — Release blocker  
**Evidence:** [`build.gradle.kts`](./android/app/build.gradle.kts#L39-L45)

The `release` build type explicitly signs with the debug signing configuration. It also does not enable R8 minification or resource shrinking.

**Impact:** Production signing identity and update continuity depend on a debug key, and release artifacts are not minimized or obfuscated. Obfuscation is a hardening measure, not a substitute for secure design.

**Recommended action:** Configure a protected production keystore through the release pipeline, keep signing secrets out of the repository, and verify the resulting release artifact before distribution. Evaluate R8 and resource shrinking with release-build tests.

### APP-05 — The full widget test suite is not green

**Priority:** P1 — High  
**Evidence:** `flutter test` run on 2026-11-28; examples include [`dashboard_header_test.dart`](./test/dashboard_header_test.dart), [`security_center_test.dart`](./test/security_center_test.dart), and [`profile_page_test.dart`](./test/profile_page_test.dart).

The full run reported **157 passed / 57 failed (214 total)**. Observed failure modes include assertions for outdated UI text/data and repeated `pumpAndSettle` timeouts.

**Impact:** The test suite currently provides an unreliable regression signal and can block CI or hide new regressions among existing failures.

**Recommended action:** Triage failures by suite, update assertions that no longer describe current UI, and replace unbounded settling with deterministic pumps and mocked async/network dependencies where animations or requests are involved.

### APP-06 — Android network policy allows cleartext to local domains

**Priority:** P2 — Hardening  
**Evidence:** [`network_security_config.xml`](./android/app/src/main/res/xml/network_security_config.xml#L1-L9)

The base configuration denies cleartext, but a domain configuration explicitly permits it for `10.0.2.2`, `127.0.0.1`, and `localhost`. The current auth API reports that localhost mode is disabled, which reduces immediate exposure, but the release configuration still contains the exception.

**Impact:** A future or alternate code path using these hosts could send requests without transport encryption.

**Recommended action:** Restrict the exception to debug builds or a dedicated development flavor, and verify release artifacts retain a deny-by-default policy.

### APP-07 — Android predictive back is disabled

**Priority:** P2 — UX  
**Evidence:** [`AndroidManifest.xml`](./android/app/src/main/AndroidManifest.xml#L14)

`android:enableOnBackInvokedCallback` is set to `false`.

**Impact:** Android 13+ users do not receive the platform predictive-back behavior.

**Recommended action:** Enable and test predictive back with the app's nested navigation and modal flows before release.

## Previously reported issues rechecked

- **MAM settlement dialog race / zero-balance settlement:** The current dialog uses `StatefulBuilder`, disables execution while pending, and requires a positive pending balance. Not listed as open.
- **RSA response-key generation blocking the UI isolate:** Current code uses `Isolate.run` for key-pair generation. The older main-isolate performance finding is stale.
- **Inactive primary tabs remaining in layout:** Current tab layers use `Offstage`, `TickerMode`, and `IgnorePointer`. The earlier finding is stale.

## Validation record

| Check | Result |
|---|---|
| `flutter analyze` | Passed — no issues |
| `flutter test` | Failed — 157 passed, 57 failed |
| Backend/live-service verification | Not performed |
| iOS release configuration review | Not performed |


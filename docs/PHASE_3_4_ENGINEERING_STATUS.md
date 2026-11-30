# VTIndex CRM — Phase 3 / Phase 4 Engineering Audit

**Updated:** 2026-11-30  
**Client:** `Moneykrishnaeducation/crm_app` — `main`  
**Backend:** `Twoface002/VT-Index_CRM` — `Application_BE`

## Executive assessment

**Release status: CONDITIONAL BLOCKED.** Source-level fixes and hardening are in place, but the current Flutter test suite has not been rerun after the latest changes, backend tests have not been executed in this environment, and no signed Android artifact or physical-device profile has been produced.

This review inspected the current Flutter and Django source. It is not a penetration test or a production runtime verification.

## Phase 3 — Performance and lifecycle

Verified in current source:
- RSA response-key generation is offloaded to an isolate and cached.
- Primary navigation tabs use offstage/ticker/interaction gating to avoid keeping all tab trees active.
- Portfolio polling is adaptive per account: 15 seconds for active positions and 60 seconds for idle accounts.
- Dart polling pauses while the app is backgrounded; the app requests native portfolio monitoring on resume.
- The Android foreground service uses a single-thread scheduled executor and per-account polling state.
- The Dart monitor now coalesces concurrent start requests and does not keep a fallback Dart timer running when native monitoring is active.
- The native executor startup guard now treats a terminated executor as restartable.

### Remaining Phase 3 work
- Profile CPU, memory, frame times and battery consumption on physical Android devices.
- Verify background operation across screen lock, task removal, process reclamation, reboot, token expiry and Android foreground-service time limits.
- Measure request count and backend latency with multiple live/demo accounts.
- Profile long trade histories and report screens with production-sized datasets.
- Reassess native service token refresh and recovery after authentication expiry.

## Phase 4 — Security and release readiness

### Findings rechecked against current source

| Finding | Current assessment |
|---|---|
| Security Center password re-verification | **Addressed in source.** The modal calls `AuthApi.verifyProfilePassword`; backend `ProfilePasswordVerifyView` validates the submitted password and returns `verified: true`. |
| MAM trading status synchronization | **Addressed in source.** Client requires a canonical status in the server response and rejects unconfirmed status. |
| Android release signing | **Addressed in source.** Release signing requires externally supplied keystore credentials; release minification and resource shrinking are enabled. |
| Cleartext local-domain exception | **Addressed in this update.** Removed the local-domain cleartext exception; network security now denies cleartext globally. |
| Predictive back | **Addressed in source.** Manifest has `enableOnBackInvokedCallback=true`. |
| Biometric credential storage | **Password replay risk addressed in source; hardware-backed biometric proof remains open.** Removed reusable account-password storage and fallback. Biometrics now gate restoration of the existing server-issued, trusted-device-bound session; automatic session restoration is suppressed while biometric gating is enabled, including when the sensor is unavailable. Legacy password entries are purged. This is an app-level biometric gate, not yet a cryptographic proof-of-biometric-possession backed by Android Keystore / iOS Secure Enclave. |
| Flutter test reliability | **Open — P1.** The last recorded full run on 2026-11-28 reported 157 passing and 57 failing tests. This result is historical and has not been rerun after the latest commits. |

### Backend coverage inspected
The backend branch contains test modules for balance-cache invalidation, trading-group IDOR, demo-account security, trusted devices, document security and other client/admin security areas. The presence of tests does not establish that they currently pass.

## Validation record

| Validation | Result |
|---|---|
| Flutter analyze | Passed in the 2026-11-28 audit; not rerun after subsequent commits |
| Flutter full test suite | Last recorded: 157 passed / 57 failed on 2026-11-28 |
| Django system checks | Not run in this environment |
| Django full test suite | Not run in this environment |
| Android debug/release build | Not run in this environment |
| Signed APK/AAB verification | Not run |
| Physical-device performance/lifecycle testing | Not run |
| Production API / MT5 / Redis integration | Not run |

## Release blockers and execution plan

1. Triage the 57 historically failing Flutter tests by failure class; update stale UI assertions and make asynchronous widget tests deterministic.
2. Complete hardware-backed biometric authentication with an Android Keystore / iOS Secure Enclave key, one-time server challenge signing, and revocable device registration. The current implementation removes password replay but is an interim session-unlock gate; do not replace the password with a long-lived static API token.
3. Run `flutter analyze`, targeted tests and the complete Flutter test suite on the current branch.
4. Run Django checks and the complete backend test suite with the supported database, cache and environment configuration.
5. Add end-to-end tests for client authorization, transaction idempotency/concurrency, notification delivery and session expiry.
6. Build and inspect signed APK/AAB using protected CI signing secrets.
7. Perform physical-device lifecycle, security and performance regression testing.
8. Review iOS signing, entitlements, secure storage and lifecycle separately before an iOS release.

**No pull request was created.** Source-level status updates must not be treated as a passing build or production sign-off.

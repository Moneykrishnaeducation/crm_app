# Phase 3 / Phase 4 verification notes

Repository pairing:
- Flutter Android application: Moneykrishnaeducation/crm_app, branch main.
- Django backend: Twoface002/VT-Index_CRM, branch Application_BE.

Verified existing implementation before this update:
- Flutter RSA response-key generation is asynchronous and cached in AuthApi.
- Primary tabs use Offstage/TickerMode/IgnorePointer.
- App lifecycle pauses Dart monitoring and resumes native portfolio monitoring.
- Android release signing requires external keystore configuration and enables R8/resource shrinking.
- Backend includes Django test modules for balance caching, authorization/IDOR, document security, trusted devices, etc.

Phase 3 observations:
- Dart monitor uses per-account adaptive polling (15s active / 60s idle), request in-flight guard, and parallel requests only for due accounts.
- Android native service polls from a single-thread scheduled executor and keeps per-account adaptive intervals.
- The native service startup guard previously only checked `executor == null || isShutdown`; it now also checks `isTerminated`.
- The Dart native-service start path now shares an in-flight start future to collapse concurrent starts and avoids retaining the fallback Dart timer when native startup is active.

Phase 4 known validation status (from committed audit dated 2026-11-28):
- flutter analyze: passed, no issues.
- flutter test: failed, 157 passed / 57 failed; failures need triage.
- This GitHub connector cannot execute Flutter, Android SDK/Gradle, Django runtime, database/Redis/MT5 integration, or physical-device profiling.
- No test, release build, runtime profile, or physical-device result is claimed by this change.

Remaining release blockers:
- Triage and fix the existing 57 failing Flutter tests.
- Run current Flutter analyze/test in a Flutter SDK environment.
- Run `python manage.py check` and the complete Django test suite using production-equivalent test settings/dependencies.
- Add or verify end-to-end API authorization and transaction concurrency tests.
- Build signed APK/AAB using protected release keystore credentials.
- Profile on physical Android hardware, including process death, app resume/pause, battery/CPU/memory, and large account/trade reports.
- Validate debug-only cleartext exception is absent from release packaged manifest/network config.
- Validate server-backed re-verification and status synchronization findings from prior client audit.

Release assessment: CONDITIONAL BLOCKED — runtime and physical-device checks have not been performed; existing widget suite is red.
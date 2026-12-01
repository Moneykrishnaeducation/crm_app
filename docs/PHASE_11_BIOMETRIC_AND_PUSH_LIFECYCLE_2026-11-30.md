# Phase 11 — Biometric recovery and push lifecycle

Date: 2026-11-30
Branch: `main`

## Findings confirmed

- Ordinary Client logout clears the authenticated session and unregisters the FCM token, but intentionally does not revoke the trusted-device record or delete the hardware-backed biometric signing key.
- The backend Client trusted-device listing returns active Client devices as `trusted`; the scheduled seven-day expiry cleanup is scoped to Admin devices only.
- The biometric public-key cache previously used a seven-day TTL. The backend now migrates still-present registrations to persistent cache entries, but a key that had already expired cannot be recovered from cache.
- The app previously left its biometric preference enabled after definitive server-side 401/403 rejection, creating a stale enabled state with no valid server enrollment.
- Push listeners were not disposed by the normal logout path, allowing foreground callbacks to remain attached after the authenticated session ended.

## Flutter changes

1. **Stale biometric enrollment recovery**
   - Added `BiometricSignIn.clearEnrollment()` to delete the local native signing key and disable the local preference.
   - On definitive biometric login 401/403 responses, the login page clears the stale local enrollment and asks the user to sign in with password and enroll again in Security Center.
   - Transient failures (network errors, 429 rate limits, 5xx responses, and expired one-time challenges) do not clear enrollment.
   - Ordinary logout does not call `clearEnrollment()`; working biometric enrollment remains available after logout.
2. **Push teardown on logout**
   - Stops accepting foreground, notification-open, and token-refresh callbacks before logout.
   - Cancels all FCM stream subscriptions and drains token registration operations already in flight.
   - Clears any queued notification action and resets initialization state.
   - App logout awaits push teardown before the authenticated API unregisters the FCM token, preventing a late token-registration request from racing the unregister operation.
   - Foreground and notification-open handlers ignore events while unauthenticated.
3. **Background data-only FCM delivery**
   - Registered a top-level Firebase background-message handler at app startup.
   - For data-only pushes, restores the local session and dispatches a local OS notification only when an authenticated session remains.
   - Notification-payload pushes are left to the operating system to display, avoiding duplicate alerts.
   - The data-only payload must include `title` and may include `body` and `notification_type`. iOS background delivery still depends on APNs content-available/background configuration at the sender.

## Backend behavior verified

- Client trusted-device records remain trusted until explicitly revoked; the seven-day expiry task filters only `SCOPE_ADMIN`.
- Biometric public-key registrations use persistent cache storage (`timeout=None`) and still-cached registrations are migrated from the previous TTL.
- Biometric login challenges are short-lived and one-use; verification checks device identity, active trust, key consistency, signature validity and atomically consumes the challenge.
- Revoking a Client trusted device deletes its cached biometric key and blacklists the device-bound Client JWTs.

## Verification limits

- Re-fetched updated Flutter source and confirmed the stale-enrollment recovery, logout push teardown, callback guards and regression test are present.
- Added a biometric enrollment cleanup test.
- Flutter analyzer, Flutter tests, Android/iOS native builds, physical-device biometric tests, Firebase delivery tests and backend integration tests were not executed.
- Server-side biometric public-key cache persistence depends on the configured shared cache backend and its operational retention/eviction policy. Cache loss still requires biometric re-enrollment.

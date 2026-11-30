# Phase 12 — Backend/mobile integration and release readiness

Date: 2026-11-30
Branch: `main`

## Confirmed integration contract

- The Flutter app registers its FCM token at `notifications/push/register/` and unregisters it during logout.
- The Django route is mounted under the client API prefix and persists tokens in `FCMDevice`.
- Django sends an alert notification plus data fields `notification_id`, `notification_type`, and `action_url`. Background OS delivery is handled by FCM/APNs; foreground delivery is rendered by Flutter.
- The Flutter background handler skips notification-payload messages to prevent duplicate local alerts. Its data-only path requires a `title` data field, which the current Django sender does not provide; the sender currently does not send data-only messages.
- Android Firebase configuration is local-only and ignored by Git. The repository has no iOS `GoogleService-Info.plist`; the iOS bundle identifier in the Xcode project is currently the template value `com.example.crmApp`, while Android uses `com.vtindex.crm`. Register distinct platform apps in Firebase and confirm the real iOS bundle identifier before release.

## Changes

- Removed the Android foreground trade monitor's `PowerManager.isInteractive` early return. Its user-started foreground service now continues its 15/60-second polling schedule while the display is off, subject to Android Doze, OEM battery policy, network availability, force-stop, and foreground-service runtime restrictions.
- Added iOS `UIBackgroundModes = remote-notification` to support background remote-notification handling. This does not replace the Push Notifications capability, APNs key, provisioning entitlement, or matching `GoogleService-Info.plist`.
- Added a GitHub Actions Flutter quality workflow to run `flutter analyze` and the complete `flutter test` suite on pushes and pull requests. The first run reported 89 informational `deprecated_member_use` notices and no analyzer warnings/errors; the workflow now treats infos as non-fatal while preserving warning/error failures.
- Expanded the backend's push/live-update setup documentation with the iOS configuration and exact current payload contract.

## Release blockers / owner configuration

- Add the Android `google-services.json` for Firebase app ID `com.vtindex.crm` locally.
- Register the intended iOS bundle ID in Firebase, add its `GoogleService-Info.plist`, configure APNs credentials and Push Notifications capability.
- Keep Django's Firebase Admin service-account JSON/file in server-side secret storage only.
- The existing audit record reports 160 passing and 58 failing widget tests. The new CI workflow intentionally runs the full suite so those failures are visible rather than silently excluded.
- Android `dataSync` foreground services are time-limited on newer Android versions. The native service already handles the OS timeout and stops cleanly; continuous tracking still depends on OS/OEM policy.

## Verification limits

Repository source and endpoint/payload contracts were reviewed. The initial CI run confirmed 89 info-level Flutter Material import deprecation notices and zero warnings/errors; the adjusted CI run must complete the analyzer and full test suite before release readiness can be claimed. No physical Android/iOS device, APNs/FCM production delivery, release signing, or store submission was performed as part of this source change.

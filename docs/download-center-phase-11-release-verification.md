# Download Center — Phase 11 release verification

This checklist covers release/device acceptance. CI checks source analysis, tests, and debug compilation; it does not simulate OS background scheduling or validate behavior on physical devices.

## Automated CI checks

The Flutter CI workflow runs on pushes and pull requests targeting main:

- flutter analyze --no-pub
- flutter test --no-pub
- flutter build apk --debug --no-pub
- flutter build ios --debug --no-codesign

A green workflow is required before release. Release builds still require private Firebase configuration and valid release-signing credentials.

## Android physical-device acceptance

Test on at least one supported Android version, including Android 13+ notification permission behavior.

- [ ] Start a download in foreground; confirm progress and completion notification.
- [ ] Start two downloads concurrently; confirm progress, notifications, pause/cancel and completion stay associated with the correct file.
- [ ] Put the app in background and lock the device; verify transfer progress and completion.
- [ ] Switch network off/on during transfer; verify retry/resume behavior and final file integrity.
- [ ] Pause, resume and cancel; confirm terminal state receives no stale progress updates.
- [ ] Swipe the app away and repeat. Record device/OS behavior; force-stop generally prevents scheduled work until the app is opened again.
- [ ] Deny notification permission, then grant it in Settings; confirm downloads still work and permission handling is accurate.
- [ ] Save to a user-selected location and open/share the downloaded file.
- [ ] Verify insufficient storage and destination cancellation do not report a false successful save.
- [ ] Verify large files do not cause memory pressure during Save to Device.

## iOS physical-device acceptance

Test on a signed development build with valid Firebase configuration.

- [ ] Download with app foregrounded and confirm completion state.
- [ ] Background and lock the device; verify actual OS behavior and record scheduling limits.
- [ ] Interrupt network and restore it; confirm retry and integrity checks.
- [ ] Test app termination separately from backgrounding. Do not promise uninterrupted transfer after user force-quit.
- [ ] Test Save to Device / share export and canceling the export sheet.
- [ ] Verify notification permission denied/granted states and push notification delivery.
- [ ] Confirm no sensitive download URL, token, or account data appears in notifications or logs.

## Release gate

- [ ] CI is green on the exact release commit.
- [ ] Physical-device results and device/OS versions are recorded.
- [ ] Release APK/AAB and iOS archive are built with production configuration and signing.
- [ ] Verify artifact version/build number and perform install/upgrade smoke tests.
- [ ] Supply Firebase config and signing material securely; never commit them to the repository.

## Known scope

Download Center checks file existence, non-zero size, and basic file signatures for supported types. These checks do not prove cryptographic authenticity. A trusted SHA-256 manifest or signed artifact metadata is required for end-to-end authenticity verification.

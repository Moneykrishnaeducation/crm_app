# Phase 9 — Test reliability and API/data integrity

Date: 2026-11-30
Branch: `main`

## Changes committed

1. **Notification clear-all partial failure**
   - Deletes notifications independently and records which deletes succeeded.
   - Removes only successfully deleted notifications from the local notifier.
   - Recomputes unread count from the notifications that remain.
   - Preserves failed items and rethrows the first failure so the UI can report that clear-all was incomplete.
2. **Notification refresh state**
   - Removed the unconditional notifier reassignment from `finally`.
   - A no-token return or failed refresh no longer emits a redundant notification-list update. Successful payload parsing remains the only refresh path that replaces the list.
3. **Withdrawal-info compatibility fallback**
   - The legacy `withdraw-info/` endpoint is now attempted only when the preferred endpoint returns HTTP 404 or 405.
   - Authentication, permission, server, and network failures propagate instead of being hidden by a second request.
4. **Push messaging disposal**
   - Cancels and nulls all stream subscriptions and resets `_initialized`.
   - A later authenticated initialization can register fresh listeners instead of believing the disposed listeners are still active.
5. **Mixed-currency dashboard integrity**
   - Detects accounts with multiple currency codes or an unspecified currency.
   - Hides combined balance, equity, margin, floating P&L, and cumulative realized-performance cards in that state.
   - Shows an explicit explanation that FX conversion is unavailable rather than summing heterogeneous amounts at a 1:1 rate.
   - Single-currency portfolio rendering is unchanged.

## Verification and limits

- Re-fetched all four changed source files from `main` after the commits and confirmed the changes are present.
- The repository's `AuditReport.md` records an earlier baseline of 159 passing and 60 failing tests across 41 test files, dated 2026-11-28. That baseline predates the Phase 1–8 remediation commits and is not a verified current result.
- Checked GitHub Actions for recent workflow runs: the repository returned zero workflow runs. The latest Phase 9 commit also has no commit status checks.
- Flutter SDK is not installed in the available execution environment, and no connected CI run is available. Therefore `flutter test`, `flutter analyze`, build, and device/API integration tests were **not run**. No claim is made that the historical 60 test failures are resolved.
- The hardcoded USD/INR fallback rate (`83.5`) remains a known risk because current callers and an existing test explicitly depend on the fallback. It needs a coordinated API/UI contract change to distinguish live, estimated, and unavailable rates before it can be removed safely.

## Follow-up

- Establish a Flutter CI workflow and run the current full suite to produce a fresh failure list.
- Repair test fixtures and plugin-channel mocks based on current test output, not the 2026-11-28 historical report.
- Add focused regression tests for partial notification deletion, withdrawal endpoint fallback classification, push service reinitialization, and mixed-currency dashboard suppression.
- Replace the implicit FX fallback with an explicit rate state and block currency-sensitive financial actions when no authoritative rate is available.

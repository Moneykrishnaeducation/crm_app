# Phase 13 — Test-suite stabilization

Date: 2026-11-30
Branch: `main`

## Baseline from GitHub Actions

Workflow run: https://github.com/Moneykrishnaeducation/crm_app/actions/runs/46422823723

- Flutter SDK resolved to stable 3.50.1.
- `flutter pub get` completed.
- `flutter analyze` initially exited non-zero because it reported 89 info-level `deprecated_member_use` notices from Flutter Material imports; it reported zero warnings and zero errors.
- CI was adjusted to use `flutter analyze --no-pub --no-fatal-infos`, preserving warning/error failures while not blocking on info-level notices.
- With that policy, analysis completed successfully.
- The full test run executed 226 tests: 170 passed and 56 failed.

## Failure classification

The failing set was not one single runtime regression. It included:
- Tests asserting sample account, profile, symbol, or PAMM manager values that the application no longer supplies.
- Tests using `pumpAndSettle()` against intentionally repeating shimmer/pulse animations.
- Tests opening password-verification UI with no verification API mock configured.
- Test viewport/layout assumptions that caused modal overflow or missing finder results.
- Outdated labels and copy after Security Center and profile UI changes.

## Test changes in this phase

- Trade Report tests now pass explicit account fixtures instead of depending on an implicit demo account. The tests no longer expect a fabricated symbol catalogue or treat local `recentTrades` as authoritative closed-trade analytics.
- Trade Report test pumping advances bounded frames instead of waiting for repeating tickers to stop.
- Pool trade modal tests provide explicit position fixtures and a full-height viewport.
- PAMM page tests assert the honest empty state when the live API is unavailable rather than tapping a sample manager.
- More profile tests no longer require the old seeded identity or a verified badge when the API has not confirmed KYC.
- Security Center tests use the current verification title, copy, validation message and an explicit successful verification callback.
- Backend FCM route regression tests were added in the backend repository during Phase 12.

## Remaining known work

The complete Flutter suite is not yet green. Other failing areas from the baseline include account creation/settings, Activity, Funds, Internal Transfer, Partnership, navigation, Profile, Security Center and some loading/layout tests. These require test-specific API fixtures or updated expectations; production code must not be weakened to satisfy stale fixtures.

## Verification limits

The Phase 13 test updates have been committed. Their latest GitHub Actions run must complete before their effect on the failure count can be stated. No local Flutter runner is available in this repository-editing session. Django route tests have not been executed here. No Android/iOS physical-device or production FCM tests were run.

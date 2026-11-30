# Phase 7 — Financial Workflow Reliability

**Date:** 2026-11-30  
**Repository:** `Moneykrishnaeducation/crm_app`  
**Branch:** `main`

## Changes

### Withdrawal fee/account consistency
- Added a monotonically increasing request generation to withdrawal-info fetches.
- A response is applied only when it belongs to the currently selected account and the latest request generation.
- Clear the previous account's fee immediately on account selection, and do not reuse it if the new request fails.
- The confirmation sheet now distinguishes an API-reported zero fee from an unavailable fee. Missing/invalid fee data is shown as **Not provided**, not incorrectly advertised as free.
- The backend remains authoritative for the final withdrawal rules and amount.

### Manual deposit proof
- Added a picker busy guard to prevent concurrent file-picker operations.
- The existing 5 MB size limit, empty-file validation, and mounted checks after picker/read awaits are retained.
- Picker busy state is released in a `finally` block, including cancellation and read failures.

## Existing protections verified in source

The following Phase 7 audit findings were already addressed in the current source and were not redundantly rewritten:
- Internal transfer pull-to-refresh calls `_loadLiveAccounts()`.
- Internal transfer page blocks route popping while a transfer is processing.
- Funds forms and withdrawal confirmation block dismissal during submission.
- Profile document/image uploads use a shared busy guard and mounted checks.
- Profile edit uses sheet-local saving state to disable repeat submissions.
- Password change has a loading/double-submit guard and sanitized fallback errors.
- Account closure has sheet-local submission state, disables controls while pending, and sanitizes unexpected errors.

## Verification limits

- GitHub source inspection confirms the edits and existing guards.
- Flutter analyzer, widget tests, full test suite, and device/API integration tests were not run in this environment.
- The audit's previously reported test failures remain unverified against a fresh local run.

# Phase 8 — Profile Trust Indicators and Release Metadata

**Date:** 2026-11-30  
**Repository:** `Moneykrishnaeducation/crm_app`  
**Branch:** `main`

## Changes

### More page KYC trust indicator
- Removed the unconditional green `Verified` label.
- The profile card now derives verification from the authenticated profile response: `is_approved_by_admin`, `verification_status` (`approved`/`verified`), `is_verified`, or `account_verified`.
- Pending, rejected, and in-review states use non-success styling and descriptive labels.
- If the profile request fails or does not provide a verification status, the card shows `KYC status unavailable`; it does not infer approval.
- The adjacent verification icon is shown only for a server-confirmed verified state.
- The field mapping follows the Django profile response and existing web-client verification logic.

### Settings release label
- Replaced the stale `V 2.20.0 (g)` label with `V 1.0.0 (1)`, matching the current Flutter `pubspec.yaml` version `1.0.0+1`.

### Regression expectations
- Updated More profile widget tests to expect the honest unavailable state when no profile verification payload is supplied.

## Previously audited findings rechecked
- MT5 APK URL has no `utm_source=chatgpt.com` parameter.
- The payment-method mojibake string is absent.
- The obsolete mock support-ticket class is absent.
- Device Management now receives the live trusted-device widget as its content; the old static device fixture branch is not used by its navigation path.

## Verification limits
- GitHub source inspection confirms the changes and profile API field mapping.
- Flutter analyzer and widget tests were not run. Device/API integration verification remains outstanding.

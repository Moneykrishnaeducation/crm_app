# Phase 5 — Critical Data Integrity Fixes

Date: 2026-11-30
Repository: `Moneykrishnaeducation/crm_app`
Branch: `main`

## Changes

### Trade Pattern Analysis
- Removed hardcoded sample trading accounts and all synthetic trade-count, win-rate, and P&L fallback values.
- Analytics now render only from `AuthApi.getClosedPositions` for the selected account and timeframe.
- Missing or invalid open/close timestamps are excluded from holding-duration buckets rather than being assigned an invented intraday category.
- Empty account, unauthenticated, loading, request-error, and no-closed-trade states do not display sample analytics.
- Retained the existing single-column mobile-card fix: a bounded `SizedBox` is used instead of an unconditional `Spacer`.

### Trade Report
- Retained the existing real account credit and computed closed P&L values.
- Added a separately guarded, account-scoped request to `AuthApi.getOpenPositions`.
- `Position P&L` is calculated from open-position floating profit.
- `Position Total P&L` includes floating profit, commission, and swap.
- If open positions cannot be loaded, the UI displays an em dash rather than presenting a false zero.
- Refresh and account changes reload open positions; a request-generation guard prevents stale account responses from overwriting the current report.

### Available MAM Pools
- Removed the hardcoded sample pool catalogue and fabricated ROI / win-rate metrics.
- Empty catalogue state explains that live provider data is not connected.
- The in-memory-only investment confirmation flow has been disabled; the UI no longer claims that an allocation was made.
- Average ROI and win rate are calculated from the pool list only when real pool records exist.

## Regression coverage added
- No hardcoded account fallback in Trade Pattern Analysis.
- No sample analytics when live closed-trade data is unavailable.
- MAM catalogue renders an honest empty state without sample pools or fabricated metrics.

## Verification status
- GitHub source inspection confirms the mock account IDs, fabricated pattern fallback, mock MAM pools, fixed MAM metrics, and in-memory invest mutation are absent from the active page code.
- Trade Report uses the open-positions API and computed position P&L fields.
- The bounded mobile card spacing remains in place.
- Flutter tests, `flutter analyze`, device layout checks, and API integration tests were not executed in this environment.
- The MAM catalogue remains intentionally unavailable until a real backend catalogue and persistent allocation endpoint are implemented. This phase disables misleading behavior; it does not implement MAM investing.

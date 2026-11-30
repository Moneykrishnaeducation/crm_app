# Phase 10 — Financial calculations and exchange-rate integrity

Date: 2026-11-30
Flutter branch: `main`
Backend branch: `Application_BE`

## Flutter changes

1. **Removed the hardcoded USD/INR fallback**
   - `AuthApi.getUsdInrRate()` now returns a nullable rate.
   - It accepts only a finite, positive numeric rate.
   - The legacy endpoint is attempted only when the preferred endpoint returns 404 or 405.
   - Network errors, timeouts, server failures, and malformed responses now produce `null`; the client no longer invents a rate of 83.5.
2. **Financial actions fail safely when conversion data is unavailable**
   - Funds deposit flows retain a zero/unavailable rate state and block conversion-dependent deposits until a live rate is received.
   - PAMM INR manual deposits show an unavailable-rate state and block submission until a valid rate is loaded.
   - USDT flows remain independent of the USD/INR rate.
3. **Accounting-aware financial number parsing**
   - Added `lib/utils/financial_value_parser.dart`.
   - Handles numeric values, currency-prefixed values, comma grouping, explicit minus signs, and accounting parentheses such as `(1,234.56)` and `USD (1,234.56)`.
   - Rejects malformed and non-finite values instead of converting them into arbitrary amounts.
   - Dashboard financial metrics and Trade Report currency formatting now use the shared parser.
4. **Regression coverage added**
   - Added `test/financial_value_parser_test.dart` for positive, negative, currency-prefixed, accounting-style, malformed, and non-finite values.
   - Updated `test/quick_actions_api_test.dart` to assert that an unavailable exchange-rate service returns no fabricated rate and does not retry a server failure against the legacy endpoint.

## Backend changes

- `USDINRRateView` now applies a bounded connect/read timeout to the external provider request.
- It validates the returned INR rate as finite and positive.
- Provider errors and malformed rates return a generic HTTP 503 response instead of leaking provider exception details.
- Both current and legacy URL routes continue to use the same response contract: `{ "rate": number }` on success.

## Existing controls confirmed

- Phase 7 already enforces minimum deposit amounts: USD 10 and INR 1,000 for the relevant funds flows. This phase preserves that validation.
- Phase 9 already suppresses combined dashboard totals when accounts have different or unspecified currencies. No FX conversion or cross-currency aggregation was introduced.

## Verification limits

- Re-fetched changed Flutter and backend files from their target branches and confirmed the new nullable-rate contract, updated callers, shared parser, regression tests, and bounded backend provider request.
- `flutter test`, `flutter analyze`, Django tests, builds, and live provider/API integration tests were not run in this environment.
- The new regression tests are committed but remain unexecuted until a Flutter runner is available.

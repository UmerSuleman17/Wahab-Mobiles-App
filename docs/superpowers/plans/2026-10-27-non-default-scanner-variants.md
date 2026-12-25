# Non-default scanner variant matching

## Goal

Resolve a scanned or manually entered variant SKU/barcode to the exact variant and carry that identity into scanner result details and Stock In/Out forms.

## Scope and acceptance criteria

- Search variant barcode and SKU case-insensitively before falling back to legacy product-level barcode/SKU lookup.
- Show the matched variant label, identifiers, quantity, and selling price in the lookup result.
- Pass an exact matched variant ID into Stock In and Stock Out routes; both forms preselect that variant.
- Preserve product-only lookup fallback, unknown-code Add Product prefill, retry/error states, and scan deduplication.
- Keep repository lookup in the existing provider/repository boundaries. No schema, generated code, service, dependency, or financial-write changes.

## Out of scope

Scanner-origin Add-to-Sale, variant selection in Product Details, serial/IMEI capture, returns, and receipt/report labels. Physical camera hardware remains outside automated test coverage.

## Verification

1. Add in-memory repository and widget tests first; confirm variant result/action routing fails before changes.
2. Verify non-default barcode and SKU lookup, exact variant display, Stock In/Out preselection, and product-only fallback.
3. Run focused scanner/stock-widget tests, targeted analysis, formatting, full Flutter suite, and diff review.
4. Update Mission 04 audit/checkpoint docs with evidence and the next incomplete slice.

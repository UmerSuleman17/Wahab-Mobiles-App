# Product detail relation names plan

## Scope

Replace `ProductDetailScreen`'s raw category/supplier identifiers with saved names. Keep the change read-only and local to repository-backed lookup providers and presentation. Preserve product, variant, and stock workflows.

## Acceptance criteria

- Products with saved category/supplier relations show their names, never raw IDs.
- Missing related records and lookup errors have explicit display values while the rest of the product detail remains usable.
- Products without either relation do not show empty relation rows.
- Focused widget tests use provider overrides or an in-memory database; no user business data is used.
- No service, schema, dependency, or financial behavior changes.

## Steps

1. Add failing Product Details widget tests for resolved names and unavailable/missing related records.
2. Add repository-backed category/supplier-by-ID providers.
3. Pass relation state into Product Details and replace identifier labels with names and honest fallback states.
4. Run the product management and stock/variant regression suites, targeted analysis, formatting, and `git diff --check`.
5. Update the repair audit and continuation checkpoint with verified evidence.

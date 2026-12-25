# Offline receipt PDF and share plan

## Scope

Add offline PDF output to the saved receipt preview. Generate the document from the saved `ReceiptData`, business profile, and receipt settings. Keep the PDF as a printable/shareable rendering of that saved transaction; do not create or update receipt records, recalculate business totals, or send anything automatically.

## Contents and layout

- Keep A4 as the printable page size, but design this as a customer-facing receipt rather than a dense accounting invoice: white background, compact business header, clear section labels, one restrained navy/blue accent, and a single prominent amount/total block. It should read at phone width when zoomed and remain clear on a grayscale printer; avoid full-page color fills and decorative elements that consume paper.
- Use two content treatments selected from the saved receipt type. Sales and purchases get an itemized receipt. Supplier and customer payments get a payment voucher, not an empty item table or a misleading subtotal/discount breakdown.
- Header: show the saved logo only when `showLogo` is enabled and the saved `logoPath` can be read. Show business name, address, phone, and email only when `showBusinessInfo` is enabled. Place the configured receipt header below this block. Omit unavailable or disabled fields without leaving empty placeholders.
- Receipt identity: put the receipt type, receipt number, and saved creation date/time together near the top. Make a voided receipt visibly say `VOIDED` in a high-contrast stamp/band that remains unmistakable in grayscale; retain the saved transaction amounts and do not imply that the PDF itself performs a reversal.
- Party: show the saved customer or supplier label, name, and phone when present. Show a saved due date only when one exists.
- Sale and purchase content: use an item table ordered as item/variant, quantity, unit price, and saved line total. Show the product name first and its exact saved variant identity (RAM, storage, color, SKU/barcode when available) as a smaller secondary line. Keep numeric columns aligned, repeat the table heading on later pages, and keep each item row together when paginating.
- Sale and purchase summary: show saved subtotal, discount only when positive, and saved total, followed by amount paid and balance due when available. Show the saved payment method, or `No payment yet` when the existing receipt data has no positive payment. Give the saved total the strongest visual emphasis; do not recompute it from displayed rows.
- Payment voucher: for supplier payments, label the main amount as paid to the saved supplier; for customer payments, label it as received from the saved customer. Emphasize the saved payment amount and show receipt number, date/time, party phone when present, saved payment method, and saved notes. Do not present payment amount as a purchase/sale subtotal or invent an account, reference, or remaining balance.
- Use the saved currency label and the app's current two-decimal formatting. Include saved transaction notes when present, then the configured receipt footer.
- Long names, variant descriptions, notes, and item lists must wrap and paginate without clipping. Add page numbers to multi-page itemized receipts; keep the receipt number visible in the page header so pages remain identifiable when separated.
- Do not print a tax line: although receipt settings contain tax label/percentage fields, `ReceiptData` has no applied tax amount and the current transaction totals do not establish one. Do not infer or add tax.

## Decisions

- Use the existing `pdf`, `printing`, and `share_plus` dependencies; do not change dependencies. `cross_file` is not currently declared directly, so use a type already exposed by the existing dependency API or add it only if compilation proves a direct dependency is required.
- Use A4 as the default printable page because the PRD does not define a paper size. Let the platform print dialog provide printer-specific settings where supported.
- Print/Save opens the platform print dialog. Share passes the generated PDF file to the platform share sheet. Do not claim that sharing delivered the file to a recipient.
- If the logo is disabled, missing, unreadable, or unsupported on a platform, omit it cleanly and preserve the business text header.
- Browsers without file-sharing support show a clear recoverable message. Do not add WhatsApp-specific behavior.

## Acceptance criteria

- A nonempty valid PDF is generated locally from saved receipt/business data, and its visible title and filename include the saved receipt number.
- Sales/purchases use the itemized layout and supplier/customer payments use the payment-voucher layout; conditional fields and void marking follow the rules above.
- The preview shows Print/Save PDF and Share PDF actions only after the saved receipt has loaded.
- Print uses the platform print/save dialog; share passes a PDF to the platform share sheet. Cancellation is not shown as a failure or successful delivery.
- Generation or platform errors show a clear message and leave receipt/database state unchanged.
- The existing preview and exact-variant rendering remain intact; no schema, financial, or unnecessary dependency changes occur.
- Tests use in-memory data and injected action handlers; no external share destination is invoked.

## Implementation steps

1. Add failing PDF-builder tests for the PDF signature and extracted text for receipt number/type, business and party fields, exact variant identity, quantity/prices/totals, payment details, notes, due date, optional logo, and void marker. Include separate supplier/customer payment-voucher content, no misleading item subtotal for payment receipts, and multi-page itemized content.
2. Add `ReceiptPdfBuilder` to render `ReceiptData` using the existing PDF dependency. Reuse existing currency, payment-method, receipt-type, and product-variant labels; do not calculate a new transaction total.
3. Add an injectable receipt-output handler provider with production implementations for `Printing.layoutPdf` and `Share.shareXFiles`.
4. Add Print/Save and Share actions to the loaded receipt preview; report failures without mutating receipt data.
5. Add widget tests for action invocation, safe filename, recoverable platform errors, and unchanged receipt data.
6. Run receipt preview/PDF tests, targeted analysis, formatting, `git diff --check`, a web build, and localhost asset smoke checks; update audit/checkpoint files.

## Files

- `lib/features/receipts/services/receipt_pdf_builder.dart`
- `lib/features/receipts/providers/receipt_pdf_actions_provider.dart`
- `lib/features/receipts/presentation/receipt_detail_screen.dart`
- `test/receipt_pdf_builder_test.dart`
- `test/receipt_detail_screen_test.dart`
- `docs/agent/COMPLETION_AUDIT.md`
- `docs/agent/DEVELOPMENT_STATE.md`
- `docs/agent/NEXT_TASK.md`
- `docs/agent/PROJECT_CONTEXT.md`
- `docs/agent/REPAIR_PROGRESS.md`

## Review focus

- Verify every displayed value and item identity comes from `ReceiptData` or its saved business/settings records; no financial totals are computed from UI inputs.
- Confirm the itemized sale/purchase and payment-voucher hierarchies are distinct and readable on screen and paper, including void status and conditional business information.
- Confirm long tables and notes paginate cleanly, and every page remains legible when printed in grayscale.
- Ensure share/print cancellation is described accurately, browser share failures remain recoverable, and no receipt/database writes occur in the PDF path.

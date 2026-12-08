# Mono live test-mode acceptance

Status: manual runbook, not yet executed. The browser harness is offline-only and must not be repurposed with real credentials.

## Prerequisites

Use the dedicated acquiring test token available through https://api.monobank.ua/ following https://monobank.ua/api-docs/acquiring/dev/test/docs--testing. Confirm the token belongs to the acquiring test environment. Test and live use the same API host; the Ruby mode flag cannot establish token type. Never supply a production token or personal account token. No real card information or credentials in chat, Git, CI logs or evidence.

Use Ruby 4.0.x, Rails 8.1.x, fresh local SQLite database; keep the Creem sandbox separate. Use a unique local account scope and positive UAH amount. The library can create and poll invoices and subscriptions; the current Mono browser routes exist only for offline acceptance. A live hosted callback receiver still needs an explicitly enabled, restricted test harness.

## Manual evidence sequence

1. Fetch the public key via authenticated GET /api/merchant/pubkey. Verify key format accepted by the adapter.
2. Create a local customer identity, product and one-time UAH price. Create a checkout via Chargeable::Checkout.create with a fresh stable local request ID. Inspect the reserved attempt and returned invoiceId/pageUrl. Do not repeat an unresolved mutation.
3. Open the real provider-hosted test page using documented test payment flow. Reconcile through Chargeable::Payments.reconcile(attempt:, adapter:) and compare provider invoice ID, reference, amount, finalAmount, currency, status and modifiedDate. Record only sanitized evidence.
4. To exercise actual webhook delivery, configure a dedicated HTTPS callback and a receiver that verifies original raw bytes and X-Sign using Chargeable::Webhooks.receive, then resolves the scoped local attempt and invokes Payments.reconcile with the persisted receipt. Expose only the callback route, cap body at 256 KiB and disable sensitive request logging. No public development UI or emulator control endpoints. Test duplicate delivery if available; otherwise record not evaluated.
5. Create a separate monthly UAH price and recurring checkout. Read Subscriptions.read_schedule. Compare provider status, interval, amount, currency and next charge date. Active status is not proof of paid access.
6. Inspect sanitized response structure from authenticated subscription/payments, date filters, pagination, individual charge ID, status, timestamp, amount, currency and cancellation/refund evidence. Enable experimental_charge_history only if its provisional shape matches. Do not fabricate renewals or paid periods when the sandbox cannot provide them.
7. Explicitly cancel only the dedicated test subscription via Subscriptions.cancel_schedule and poll confirm_cancellation if necessary. No refundAmount, no automatic retry after timeout. Verify actual cancellation status and that the command remains unique.
8. Record actual outcomes in the release checklist. Mark unavailable cases not evaluated. Remove test callback/tunnel and revoke or rotate test credentials as appropriate.

## Important limitations

No standalone live Mono browser UI or public webhook receiver has been installed by this runbook. The offline emulator's synthetic history is not evidence of the bank response schema. A fresh test checkout must not be attempted with production credentials. Full recurring paid-period lifecycle remains blocked until individual charge evidence and semantics are known.

References: https://api.monobank.ua/docs/acquiring.html and RFCs 0009-0013.

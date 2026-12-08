# RFC 0009: Amount-based hosted checkout

Status: implemented in the development branch; offline CI and live test-mode acceptance pending.

## Evidence

Official merchant API: https://api.monobank.ua/docs/acquiring.html
Test environment: https://monobank.ua/api-docs/acquiring/dev/test/docs--testing

Invoice creation accepts an integer amount, ISO 4217 numeric currency code, merchant reference, and payment type. It returns invoiceId and pageUrl. Unlike Creem, Mono does not need a remote product ID.

## Decision

Introduce the explicit amount_hosted_checkout capability alongside hosted_checkout. Chargeable::Checkout.create selects exactly one strategy. An amount-based attempt snapshots the local one-time amount and currency before any remote request, with both external mapping fields nil. The new migration permits a nullable pair but rejects partially populated mappings.

Only positive UAH one-time prices are supported initially. No customer or product mapping is invented. The local request ID is passed as merchantPaymInfo.reference, not assumed to be a provider idempotency key. The same local request ID cannot create a second invoice after a transport failure.

The client uses the documented X-Token header, peer-verified HTTPS, bounded connection/read/write timeouts, sanitized errors and zero automatic retries. The adapter validates the hosted URL against the documented pay.mbnk.biz host. Live token and test token use the same API host: mode: :test is a caller assertion, not an independently verified token property. Supply only a test token from the documented test portal. Never use a production token during acceptance.

The read-only invoice_status client method returns the provider response. It is not a payment confirmation service. Do not log or persist raw responses containing payment information.

## Not in this change

Signed webhooks, payment persistence/settlement, refunds, recurring payments, tokenization, fiscalization, emulator and live acceptance. A successful invoice creation is pending, not paid, and must not grant entitlements. Merchant configurations with fiscalization requirements may need additional documented invoice fields. Reject or investigate ambiguous attempts; do not automatically create another request ID.

Next: validate signed invoice status events and define reconciliation against the scoped immutable attempt before exposing paid state.

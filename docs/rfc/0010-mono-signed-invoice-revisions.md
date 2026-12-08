# RFC 0010: Mono signed invoice revisions

Status: implemented in development; offline CI and live acceptance pending.

## Source contract

- https://monobank.ua/api-docs/acquiring/dev/webhooks/get--api--merchant--pubkey
- https://monobank.ua/api-docs/acquiring/dev/webhooks/verify
- https://api.monobank.ua/docs/acquiring.html

Mono signs the original invoice-status body with ECDSA/SHA-256. The X-Sign header contains a Base64-encoded DER signature. GET /api/merchant/pubkey returns JSON with a Base64-encoded PEM public key. Invoice create accepts an optional webHookUrl. Events may arrive out of order; modifiedDate is the provider revision timestamp. Expired status is not delivered via webhook.

## Configuration

```ruby
client = Chargeable::Mono::Client.new(
  token: ENV.fetch("MONO_TEST_TOKEN"),
  mode: :test,
  webhook_url: "https://merchant.example/webhooks/mono"
)
adapter = Chargeable::Mono::Adapter.new(
  client: client,
  account_key: "merchant",
  webhook_public_key: client.webhook_public_key
)
# In a host endpoint, use the original raw request bytes and X-Sign header.
# Chargeable::Webhooks.receive(adapter: adapter, raw_body: request.raw_post, signature: request.headers["X-Sign"])
```

Obtain the key using the authenticated client and cache/configure it for the relevant account. Key refresh is explicit; do not fetch a key on every invalid public request. On a verified rotation, fetch a fresh key and rebuild the adapter. Automated bounded rotation and endpoint handling remain later work.

## Normalization and safety

Verify raw bytes before JSON parsing. Accept Base64 public PEM for P-256 only, not private keys. Bound body/signature/key sizes and reject invalid signatures. Normalize invoice ID, status, integer minor amounts, currency code, optional merchant reference and final amount, with millisecond-or-coarser provider timestamps. Do not persist card data, raw JSON, cancellation details or arbitrary metadata.

Mono does not include a separate event ID. Construct a revision ID from SHA-256 of invoice ID and canonical UTC modifiedDate. Existing scoped receipt uniqueness deduplicates identical deliveries; different signed bodies with the same invoice revision are a conflict and require reconciliation, even if only serialization or nonessential fields changed. This is an intentionally conservative policy, not a provider-defined event ID. All revisions are journaled including older arrivals. A receipt does not alter the checkout or prove payment settlement.

The configured account/mode is the local endpoint scope, not an authenticated merchant or mode field in the event. Public-key verification alone does not establish ownership of a particular invoice. Before applying any paid state, check the immutable attempt, provider invoice ID, reference, currency and amount, and reconcile via the authenticated merchant API as required. Never grant entitlements from a redirect or a webhook receipt alone.

No automatic key rotation, payment state transitions, refunds, subscriptions, public host endpoint, or live acceptance are implemented in this change.

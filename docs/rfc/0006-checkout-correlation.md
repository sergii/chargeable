# RFC-0006: Durable checkout attempts and correlation

Status: draft implementation, acceptance pending CI.

Reserve a unique request ID in a persisted checkout attempt before invoking provider transport. Reject calls made inside a host database transaction: a later rollback must not erase the attempt after a remote side effect. A duplicate request in the same provider/mode/merchant scope raises without another POST. A timeout or interrupted process leaves the attempt unresolved; no automatic retry or recovery network call. The host should supply a stable request ID per intended checkout, and must not retry with a new ID automatically.

Snapshot local amount, currency, mapped product/price ID and existing external customer ID. Store only the external checkout ID on successful transport; no hosted URL persisted. The response must agree with the attempt's scope and request ID. A signed checkout completion can correlate an unresolved attempt by request ID, including when the HTTP response was lost.

Correlation is an explicit operation on a persisted verified receipt. Creem normalizes checkout.completed only with completed checkout and paid order, consistent customer/product IDs, and valid amount/currency. The core verifies scope, request ID, known external checkout ID, expected product, exact amount/currency, and known customer identity. It locks the attempt, binds one completion receipt and rejects conflicting matches. No email linking, new external customer mapping, subscription creation, entitlement or payment ledger effects.

Strict exact amount matching is conservative: tax, discounts, trials and currencies with provider-specific amount rules may need reconciliation before correlation. This is not a general settlement guarantee or production-ready fulfillment flow. Receipt ingestion remains separate; host must commit it before processing. Trusted host code is responsible for endpoint routing and database access.

Sources: https://docs.creem.io/skills/creem-api/WEBHOOKS and https://docs.creem.io/skills/creem-api/REFERENCE (reviewed 2026-12-08).

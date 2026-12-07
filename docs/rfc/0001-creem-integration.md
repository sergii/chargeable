# RFC-0001: First provider integration

Status: in progress

## Scope

Creem is the first real provider. Start with a transport client and an offline test suite, then implement hosted checkout mapping, signed webhook verification and durable subscription state. No live API requests in CI. Test mode is the default; production requires explicit selection.

## Sources (reviewed 2026-12-08)

- https://docs.creem.io/skills/creem-api/REFERENCE
- https://docs.creem.io/skills/creem-api/WORKFLOWS
- https://docs.creem.io/skills/creem-api/WEBHOOKS

The published v1 reference describes separate test and production API hosts, API-key authentication, checkout creation by product ID and a hosted checkout URL in the response. A request ID is documented as a tracking identifier, not established here as an idempotency guarantee.

## Implementation stages

1. HTTP transport, explicit environment selection, safe errors and offline tests.
2. Map internal customer and price references to provider identifiers. Return a provider-neutral checkout result with a hosted URL. Do not grant access on checkout creation.
3. Verify webhook HMAC against the original body before decoding. Add durable event ingestion and deduplication in the engine; do not assume event arrival order.
4. Map subscription states and reconcile with the provider. Define what happens on failed payments, cancellations and refunds.
5. Verify with real test-mode credentials and document the evidence.

## Acceptance boundaries

No automatic retries of checkout POSTs until their idempotency semantics are verified. No API credentials or raw provider error bodies in logs. Unknown response schemas fail explicitly. Hosted checkout normalization is implemented in RFC-0003; all other real capabilities remain disabled. Live sandbox acceptance remains unverified until an actual authorized test account is available.

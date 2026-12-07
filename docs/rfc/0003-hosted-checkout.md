# RFC-0003: Hosted checkout

Status: implemented in draft, acceptance pending CI.

The core resolves a local price and its exact provider, mode and merchant mapping. A configured adapter instance supplies the scope; the caller does not select a separate environment that could disagree with the transport. Creem maps a product ID to a hosted checkout. It verifies the response mode, pending status, ID and HTTPS redirect to checkout.creem.io (the documented host). Other hosts are rejected until verified. The local customer reference stays in the normalized result; customer synchronization is future work.

The first hosted checkout result is a value object, not a durable payment or subscription. The caller supplies a stable request ID or receives a generated UUID. There is no automatic retry, durable correlation or access grant. The host must authenticate the customer, authorize price selection and persist correlation before any production use. Catalog amounts are not yet reconciled with remote prices. No real credentials or live requests in CI.

Source: https://docs.creem.io/skills/creem-api/REFERENCE (reviewed 2026-12-08).

The simulated checkout API remains separate from hosted checkout to prevent a fake session from being used as a redirect. Production configuration requires an explicit client mode.

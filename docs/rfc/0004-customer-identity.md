# RFC-0004: Billing identity

Status: implemented in draft; acceptance pending CI.

The host supplies an opaque, globally unique billing reference (for example account:123). Chargeable persists that reference independently of the host's User, Account or Organization models. It does not impose a polymorphic owner or copy email addresses. Host authentication and authorization are mandatory at the call site.

Provider mappings are scoped by provider, mode and logical merchant account. Both local-to-external and external-to-local identity uniqueness are enforced by the database. Missing mappings are allowed for first-time customers. An existing scoped mapping is passed to Creem checkout as customer.id. No mapping is inferred from email or copied across merchant accounts or environments.

The initial mapping must be provisioned by trusted host code. Automatic identity linking will require verified webhook delivery and durable checkout correlation. An untrusted redirect, email address or customer ID cannot establish ownership. This PR deliberately does not implement a customer portal, remote customer creation, customer synchronization, or payment confirmation.

Source: https://docs.creem.io/skills/creem-api/REFERENCE (reviewed 2026-12-08). The create-checkout endpoint supports an optional customer object with an existing customer ID.

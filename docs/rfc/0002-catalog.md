# RFC-0002: Minimal catalog and provider mapping

Status: implemented in draft; acceptance pending CI.

## Scope

The engine owns an application-wide catalog of products and prices. A product has a stable local key; each price has a globally unique local key, integer amount in minor currency units, a three-letter uppercase currency code, and an optional billing period. Currency syntax is checked, not currency membership or provider-specific support. No floating-point money arithmetic.

Each price can map to one external object for a provider, mode and caller-defined account key. The external kind distinguishes product IDs (as used by Creem checkout) from price IDs (other providers). Each external object can refer to at most one local price within the same scope. Test and production must never fall back to each other. The account key is a non-secret logical identifier, not an API credential. Missing mappings fail explicitly.

## Ownership and limits

Rails host applications own database setup and migration execution; no SQLite runtime dependency is imposed by the engine. SQLite is initially used in automated persistence tests. PostgreSQL and other databases are not yet verified. This catalog is global to the host application; tenant-specific catalogs are not implemented. Price history, immutable pricing, currency exponent rules, catalog synchronization, tax and discounts require later design. No checkout is sent and no provider capabilities are enabled by this change.

The mapping is provisioned explicitly by the host application, not discovered from an untrusted user input. Provider mapping and checkout orchestration will be connected in the next stage.

## Acceptance

- Model validations, foreign keys and uniqueness constraints.
- Test/production and merchant-account separation.
- Missing mapping raises explicitly.
- Main gem packages models and migrations; no adapter dependency.
- No real provider credentials or network calls in specs.

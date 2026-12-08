# Changelog

This file records changes to the `chargeable` core gem. Adapter-specific changes are tracked in each adapter directory. Versions are independent; entries under Unreleased do not imply publication.

## [Unreleased]

### Added
- Rails 8.1 engine on Ruby 4.0 with a provider registry, capability contracts and a simulation-only Fake provider.
- Catalog products, prices and scoped provider mappings.
- Customer identities and explicit external customer mappings.
- Hosted checkout attempts reserved before external requests, with strict completion correlation.
- Scoped, deduplicated webhook receipts and limited subscription lifecycle persistence (registration, paid periods, cancellation).
- Shared RSpec provider and subscription contracts, Dummy Rails integration host, and standalone Playground.
- Ephemeral Linux browser acceptance and independent gem packaging checks.

- Explicit amount-based hosted checkout strategy with optional external mapping pair and one-time price snapshot.

- Provider-neutral payment snapshot and unique per-attempt payment persistence for amount-based invoices.

- Amount-based recurring checkout, scoped subscription schedule reads and durable no-refund cancellation commands.

### Verification
- CI run [46](https://github.com/sergii/chargeable/actions/runs/47963927530): 143 fast and 204 full RSpec examples passed, all five jobs green, both independent browser emulators passed.
- SQLite and simulated provider acceptance only. Live sandbox and production acceptance remain open.

### Adapters
- [chargeable-creem](gems/chargeable-creem/CHANGELOG.md)
- [chargeable-mono](gems/chargeable-mono/CHANGELOG.md) - test-mode amount-based hosted checkout and authenticated one-time payment reconciliation; no payout or refund ledger.

No version has been published by this project workflow. See [release acceptance](docs/releases/0.0.1-acceptance.md).

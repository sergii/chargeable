# Changelog

## [Unreleased]

### Added
- Independent adapter gem foundation for plata by mono online acquiring.
- Provider registration under `:mono`.
- Shared provider contracts for unsupported operations and independent package acceptance.

- Test-mode UAH invoice creation and authenticated invoice status retrieval via the documented merchant API.
- Amount-based hosted checkout with a durable local attempt and strict HTTPS redirect validation.

- Opt-in HTTPS invoice callback, authenticated public-key retrieval, and raw-body ECDSA/SHA-256 verification.
- Allowlisted invoice revisions with provider timestamps and scoped receipt deduplication.

- Authenticated invoice reconciliation and a persisted one-time Payment snapshot; exact invoice, merchant reference, currency and amount matching.
- Conservative handling of stale revisions, unknown states, unexpected final amounts and cancellation evidence.

- Test-mode recurring hosted checkout and authenticated read-only subscription schedules.

No full settlement ledger, automatic key rotation, recurring charge reconciliation, cancellation commands, production support, or publication yet.

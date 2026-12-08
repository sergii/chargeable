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

No payment settlement confirmation, automatic key rotation, recurring payments, production support, or publication yet.

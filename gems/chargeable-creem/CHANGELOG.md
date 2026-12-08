# Changelog

This file records changes to the independently packaged `chargeable-creem` adapter.

## [Unreleased]

### Added
- Explicit test and production API modes, TLS peer verification and sanitized HTTP errors.
- Hosted checkout with product mapping and optional existing customer ID.
- HMAC verification of raw webhook bytes, allowlisted event normalization, checkout completion and subscription lifecycle mapping.
- Reusable provider contracts and an independent TypeScript HTTPS emulator exercised by Chromium acceptance tests.

### Fixed
- Reject unsupported correlation and lifecycle operations when webhook verification is not configured.
- Map Creem production wire mode `prod` to the internal `production` scope.
- Normalize expanded nested subscription customer/product entities to IDs without storing unrelated personal data.
- Reject inconsistent checkout request/product echoes and mismatched nested subscription mode.

### Verification
- Offline integration and OpenAPI structural-subset validation passed in CI run [29](https://github.com/sergii/chargeable/actions/runs/47955856643).
- Actual Creem Test Mode responses, payment flow and webhook delivery still require live acceptance.

Offline acceptance: [CI #46](https://github.com/sergii/chargeable/actions/runs/47963927530) passed. Live acceptance remains outstanding.

The initial 0.0.1 version is not yet released.

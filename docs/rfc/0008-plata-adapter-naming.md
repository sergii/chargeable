# RFC 0008: Plata by mono adapter naming

Status: proposed; not part of the v0.0.1 implementation scope.

## Decision proposal

Prefer `chargeable-plata` for an adapter to the Plata by mono merchant acquiring product, rather than `chargeable-mono`, which could suggest support for the entire monobank ecosystem. Use `Chargeable::Plata` and provider key `:plata`.

Keep the adapter in the existing monorepo at `gems/chargeable-plata/`, as an independently packaged gem that depends on core. The core must not depend on Plata. No extra `mono-plata` namespace or umbrella gem is needed for the first integration. Check gem name availability and the provider's branding before implementation/publication.

Plata is a payment gateway/acquirer, not a Merchant of Record. Do not assume that its recurring payment, tax, settlement, invoicing, or merchant responsibilities are identical to Creem's. Confirm the current API, card tokenization, recurring payment ownership, webhook authentication, sandbox and payout contracts first. Identify supported capabilities explicitly and run the shared contracts. Extend core abstractions only where real evidence requires it.

Reference: https://monobank.ua/plata-by-mono

## Scope gate

Do not scaffold or publish a third gem until Creem live acceptance is complete and the next adapter scope is approved. Keep the existing two-gem architecture for v0.0.1.

# RFC 0008: Mono adapter naming

Status: naming agreed; scaffold approved by the owner. Live implementation remains outside the v0.0.1 Creem acceptance scope.

## Naming decision

Use `chargeable-mono` for the Ukrainian monobank merchant acquiring adapter (plata by mono), with namespace `Chargeable::Mono` and provider key `:mono`.

Avoid `chargeable-plata`: Banco Plata is also a Mexican banking brand, so the shorter Plata name can be ambiguous internationally. The Mono name identifies the intended ecosystem while documentation must specify that the initial supported product is plata by mono online acquiring, not the entire monobank API.

Keep the adapter in the existing monorepo at `gems/chargeable-mono/` as an independently packaged gem depending on core. Core must not depend on Mono. Check RubyGems name availability and provider branding before implementation/publication.

## Integration boundary

Plata by mono is an acquiring/payment gateway product, not a Merchant of Record. Do not assume that recurring payments, tax, settlement, invoicing or merchant responsibilities are identical to Creem's. Confirm current API contracts, card tokenization, recurring payment ownership, webhook authentication, sandbox and payouts before implementing. Use shared provider contracts and extend core only when evidence requires it.

References:
- https://monobank.ua/plata-by-mono
- https://bancoplata.mx/en/about

## Scope gate

The owner approved creating the independent Mono scaffold. The documented invoice create/status contract is reviewed; the first implemented capability is amount-based hosted checkout. Do not publish Mono or treat it as a complete payment integration until verified settlement and live acceptance. The original Creem live acceptance gate is unchanged.

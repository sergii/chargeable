# ADR-0001: Rails-first modular billing architecture

Status: accepted direction; foundation implementation pending validation.

Chargeable is a Rails engine in the repository root. Provider-neutral domain and persistence belong to it. Creem is the first real provider, distributed as an independently packaged Ruby gem under gems/chargeable-creem. The core must not depend on adapter code. The adapter depends on the public provider contract. The standalone playground consumes both via Bundler path dependencies; the dummy app tests engine integration.

No separate core, rails, metering, entitlements or credits gem in this phase. Their internal boundaries can support later extraction if real consumers justify it. Additional provider gems are future work. The built-in fake provider is explicitly non-financial.

The first PR establishes packaging, boot, test and provider registration contracts. It does not define production billing persistence or implement real checkout, webhooks, idempotency, reconciliation or tax logic. Those require separate design and acceptance criteria. A fake provider does not prove portability across real providers.

Supported versions: Ruby 4.0.x and Rails 8.1.x only. CI uses the latest available patch releases within those series. Fast checks gate the test suite, playground and independent package validation; superseded runs are cancelled. MIT license. No RubyGems publication until explicit release approval.

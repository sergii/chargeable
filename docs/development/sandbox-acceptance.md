# Sandbox acceptance

Status: offline acceptance passed; real provider acceptance not yet executed.

Use Ruby 4.0.x and Rails 8.1.x. Create a monthly recurring test product in the Creem dashboard, without trial, discounts or tax variations that would change the expected amount. Copy its test product ID, amount in minor units and currency. Use a dedicated test API key and dedicated webhook secret. Never reuse production credentials. Configure only test-mode dashboard webhooks.

From the repository root:

```sh
cd playground
bundle install
export CREEM_SANDBOX=1
export CREEM_PRODUCT_ID=prod_example
export CREEM_AMOUNT_MINOR=1000
export CREEM_CURRENCY=EUR
# Set CREEM_API_KEY, CREEM_WEBHOOK_SECRET and PLAYGROUND_PASSWORD securely.
# Use a unique password of at least 16 bytes.
bin/rails runner script/prepare_sandbox.rb
bin/rails server -b 127.0.0.1
```

Open http://localhost:3000 and authenticate as playground using PLAYGROUND_PASSWORD. Click the sandbox checkout button, complete the test checkout, then return to the local dashboard and refresh it. No success redirect is treated as confirmation. The checkout is correlated only through a verified webhook.

Expose only POST /webhooks/creem through an HTTPS reverse proxy/tunnel that forwards to the local server. Do not expose the development server generally or disable Rails host protection. Configure the specific trusted tunnel host via PLAYGROUND_WEBHOOK_HOST. Enforce a 256 KiB request body limit at the proxy and disable request body/header logging there. Use a test endpoint in Creem, subscribed to checkout.completed, subscription.paid and subscription.canceled. The webhook endpoint uses HMAC rather than browser credentials. The UI uses HTTP Basic authentication when enabled. Keep the UI local.

Acceptance evidence: checkout attempt, verified receipt, correlated recurring checkout, subscription registration, paid period, duplicate receipt and cancellation. Capture sanitized IDs/statuses only, never credentials or raw payloads. If paid arrives before checkout registration, the receipt remains stored, response is 503 and the provider can retry. For controlled manual replay:

```sh
CREEM_EVENT_ID=evt_example bin/rails runner script/replay_webhook.rb
```

Do not blindly replay stale/conflicting events or retry unresolved checkout attempts with a new request ID. Exact amount matching, partial lifecycle and absence of reconciliation remain known limitations. This is a single-merchant local test harness, not a production application. CI uses an independent offline TLS emulator, not a live Creem account.

References: https://docs.creem.io/skills/creem-api/REFERENCE and https://docs.creem.io/skills/creem-api/WEBHOOKS.

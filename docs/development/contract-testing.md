# Contract and acceptance tests

## Shared provider contracts

Use `it_behaves_like "a provider", expected_capabilities` for every adapter and every configuration that changes its capabilities. The expected capability list is explicit, not derived from the implementation. Every unsupported operation must raise UnsupportedCapabilityError; no conditional examples silently pass.

Opt in to the shared examples for simulated checkout, hosted checkout, webhook verification, and subscription lifecycle. Provider-specific fixtures and transport stubs belong in the consuming spec. A shared example must assert provider-neutral results, not Creem payload shape. The Fake provider remains simulation-only; it must reject real checkout and subscription operations.

The shared subscription integration examples exercise persisted registration, paid periods, renewals, late delivery, and cancellation. Provider-specific tests still cover payload validation and mapping. Only Creem implements real-provider capabilities today; the contracts are a starting point, not proof of compatibility with a second real provider.

## CI layers

1. Quick syntax/whitespace checks.
2. Unit and provider contracts, then full RSpec suite with the Dummy Rails host.
3. Playground in-process HTTP acceptance.
4. Ephemeral Linux browser acceptance: standalone Puma process on loopback, temporary SQLite database, headless Chromium driven by Playwright. The real Net::HTTP client exchanges TLS requests with an independent stateful TypeScript Creem emulator and the real controller's external 303 destination is asserted and rewritten to a loopback hosted-page fixture in the test-only Rack wrapper. The emulator emits signed webhooks over actual HTTP. Its request, response and emitted event shapes are validated against a pinned structural subset of official OpenAPI. No real Creem credentials, external API requests, or payments. Browser redirect-chain routing alone cannot safely intercept the second hop.
5. Independent gem build, installation and acceptance.

The browser harness uses its own test-only Rack entrypoint, not a route or override in the normal application. It starts and stops the server and deletes the database on exit. No persistent deployment or public URL is created. Live Creem sandbox acceptance is still a separate manual gate.

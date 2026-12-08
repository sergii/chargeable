# Mono offline emulator acceptance

Run from playground after bundle install and installing the pinned Node browser dependencies and Chromium:

```bash
bash script/verify_browser.sh
```

The existing ephemeral acceptance runner starts Puma on loopback port 39177, Creem on 39178 and Mono on 39179. Both provider processes use the temporary TLS certificate; the Mono Ruby client retains peer verification and only the test transport is redirected to loopback. The Mono emulator generates its own ephemeral P-256 key pair, exposes the public key through the authenticated API, and signs original webhook bytes with ECDSA/SHA-256. All control endpoints are test-only. The webhook callback is fixed to the loopback test host, not externally configurable. The browser never visits a real payment provider; the test wrapper checks the original 303 Location then rewrites it to a local hosted page fixture.

Mono routes are enabled only for the isolated Rails test harness, with basic authentication and CSRF on browser mutations; the webhook uses signature verification. No real bank requests, tokens, cards or payments. Temporary database, certificates and both emulator processes are removed on exit.

## Evidence

- Real browser checkout with invoice and recurring strategies, exact request fields, scoped pending attempts.
- X-Token authentication and TLS peer verification.
- Actual signed HTTP webhook delivery, invalid signatures, repeated delivery and late prior revision.
- Authenticated invoice status reconciliation before marking one-time payment paid.
- Simulated subscription activation and renewal, paginated history observations and no paid period granted.
- Cancellation without refund, confirmed via authenticated read, duplicate command suppressed.

The invoice and subscription request fixtures are based on the reviewed merchant API documentation (see RFCs 0009-0013). This is a handwritten narrow contract, not a full official OpenAPI implementation. Charge-history response shape is provisional community SDK evidence, explicitly enabled only for the harness. Synthetic schedule activation and renewal do not verify the real bank's lifecycle semantics. The actual hosted page is not emulated beyond a local fixture. No live acceptance, settlement ledger, recurring paid-period lifecycle, refund or production readiness claim.

The sequential CI gate retains quick checks, specs, HTTP acceptance, browser acceptance for both emulators, and independent gem package acceptance. M6 offline acceptance passed on PR #18 [CI #46](https://github.com/sergii/chargeable/actions/runs/47963927530). M5 paid-period evidence and M7 live sandbox remain open.

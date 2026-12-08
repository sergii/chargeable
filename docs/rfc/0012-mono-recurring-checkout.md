# RFC 0012: Mono recurring checkout and schedule reads

Status: implemented in development; offline CI and live verification pending.

## Documented contract

- https://monobank.ua/api-docs/acquiring/methods/subscription
- https://monobank.ua/api-docs/acquiring/methods/subscription/get--api--merchant--subscription--status
- https://monobank.ua/api-docs/acquiring/methods/subscription/get--api--merchant--subscription--payments
- https://monobank.ua/api-docs/acquiring/methods/subscription/post--api--merchant--subscription--edit

Create sends amount, ccy and interval (e.g. 1m or 2w), and returns subscriptionId and pageUrl. The documented create request does not have a merchant reference or idempotency key. The local request ID stays local. A lost response leaves an unresolved attempt: do not create a replacement with a new request ID automatically.

The same Checkout.create entrypoint selects mapped checkout, amount-based invoice, or amount-based recurring checkout based on the price and advertised capabilities. The local recurring attempt is reserved before the POST and snapshots amount, currency and interval. Its external checkout ID denotes the returned provider subscription ID, not an invoice ID. No external product mapping is invented. Initial support is positive UAH prices in test mode.

Subscriptions.read_schedule reads provider status by the established ID using the authenticated merchant token, verifies the attempt scope and amount/currency/interval, and returns a normalized read-only Schedule with next charge date and optional aggregate counts. Wallet data and raw provider bodies are not persisted or exposed by this service. Host authorization remains mandatory. Provider active status, aggregate counts and next charge date are not evidence of a paid period. No Subscription or Payment is created by a schedule read.

## Remaining M5 work

The published payment history endpoint documents the query contract, but the response shape was not available in the reviewed page. Verify individual charge identity, successful amount, currency, timestamps, refund/cancel semantics and history pagination before mapping renewals or paid periods. Verify the distinct subscription charge/status webhook bodies before attaching callbacks. Implement cancellation explicitly using the documented edit API; its successful response is empty. Do not advertise subscription_lifecycle for Mono until individual charge reconciliation is implemented and verified. No automatic retries of ambiguous mutation requests, no real payment or cancellation requests were issued.

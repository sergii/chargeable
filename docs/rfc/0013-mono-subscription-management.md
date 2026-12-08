# RFC 0013: Mono charge observations and cancellation

Status: implementation in development; offline CI and live verification pending.

## Evidence

- Official history request: https://monobank.ua/api-docs/acquiring/methods/subscription/get--api--merchant--subscription--payments
- Official cancellation contract: https://monobank.ua/api-docs/acquiring/methods/subscription/post--api--merchant--subscription--edit
- Provisional history response shape: https://pkg.go.dev/github.com/OlexiyOdarchuk/go-monobank-sdk/v2@v2.3.0/acquiring#SubscriptionPayment
- Pagination: https://pkg.go.dev/github.com/OlexiyOdarchuk/go-monobank-sdk/v2@v2.3.0/acquiring#Pagination

The official history page documents request filters, not the successful response schema. The community SDK describes payment amount, currency, status and charge timestamp, without a per-charge ID. Enable experimental_charge_history explicitly to inspect normalized observations. Validate scope, schedule, expected amount/currency and pagination; reject ambiguous repeated timestamps within a page. Do not persist observations as unique charges or infer paid periods, refunds or access from them. Cross-page collisions and ordering require live evidence. The response schema and status vocabulary remain provisional.

## Cancellation

Explicitly authorized host code calls Subscriptions.cancel_schedule with a persisted recurring checkout attempt and matching adapter. The authenticated status read verifies the ID, scope, amount, currency and interval. A unique cancellation command is reserved before POST. The request contains subscriptionId and action=cancel, never refundAmount. A 200 empty body (or empty JSON object) is accepted as acknowledgement only. A subsequent authenticated read confirms cancelled status. A timeout leaves the command unresolved; callers may poll using confirm_cancellation, never automatically resend. A previously cancelled subscription requires no mutation.

The durable command tracks unresolved, acknowledged or confirmed. It does not update a Creem subscription, refund money, revoke access or create a paid period. No production token or live call was used in development. Host authorization, dedicated test token, PostgreSQL/concurrency validation, actual renewal evidence and refund accounting remain necessary.

## Remaining M5 gate

Recurring checkout and schedule inspection, experimental charge history and explicit cancellation are implemented. Full subscription_lifecycle support remains disabled until real provider charge evidence and paid-period semantics have been verified. Do not use aggregate success counts or a next charge date as settlement evidence.

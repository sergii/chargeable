# RFC-0007: Minimal subscription lifecycle

Status: draft; CI pending.

A recurring checkout attempt snapshots its interval at reservation. Older attempts without that snapshot are not eligible automatically. Register a local subscription only from the paid, correlated checkout with a consistent recurring order and nested subscription/customer/product IDs. Registration is idempotent and initially awaits a separate paid subscription event. No access is granted.

A signed subscription.paid event with an active provider status, transaction ID and a valid period can advance the paid-through period for the exact registered subscription and customer/product scope. A signed subscription.canceled event sets terminal local canceled status and preserves the last confirmed paid period. The receipt ID and provider timestamp are stored atomically with the subscription update. A repeat of the latest receipt is a no-op; older/equal-time different receipts, non-advancing periods and events after cancellation fail closed for reconciliation. An event arriving before registration remains in the journal and can be replayed explicitly.

Subscription events do not prove the monetary amount of a renewal. There is no payment ledger, entitlement policy, automatic replay, remote cancellation command, trial/paused/expired/update processing or remote reconciliation. No automatic customer mapping is created; the registered subscription carries its own scoped customer identity. Host code must invoke register/apply after receipt commit. Test fixtures reflect the documented shapes, not live acceptance.

Source: https://docs.creem.io/skills/creem-api/WEBHOOKS (2026-12-08).

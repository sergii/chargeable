# RFC 0011: One-time invoice payment confirmation

Status: implemented in development; offline CI and live test-mode acceptance pending.

Source: https://api.monobank.ua/docs/acquiring.html (invoice create, invoice status and webhook delivery).

The new capability is payment_confirmation. A signed receipt is an optional trigger; an authenticated read of the exact provider invoice is required before creating or updating a Payment. Polling also handles invoices without callbacks, including expiration.

```ruby
payment = Chargeable::Payments.reconcile(
  attempt: attempt, adapter: mono, receipt: verified_receipt
)
# Or poll without a receipt:
payment = Chargeable::Payments.reconcile(attempt: attempt, adapter: mono)
```

The service accepts only a persisted amount-based one-time attempt with an established external invoice ID. It validates the provider/account/mode scope, exact invoice ID, merchant reference, original amount, and currency. For paid status, the final amount must equal the reserved positive amount. Provider revision time must not precede the signed notice or stored payment. Network I/O is outside the transaction; the attempt is revalidated under its row lock before updating the unique payment. Identical revisions are idempotent.

Supported normalized states: pending (created/processing), paid (success with exact final amount and no known cancellation), failed (failure/expired), review_required (unknown state, hold, cancellation or unexpected final amount). A paid payment can downgrade to review_required, and review_required is sticky until explicit reconciliation tooling exists. This is a conservative last-observed invoice state, not a financial ledger, payout confirmation or entitlement signal. A conflicting or failed read raises without mutating existing state. Host code must handle reconciliation failures and stale observations, not grant access solely from an old paid row.

No cancellation commands, chargebacks, partial refund accounting, automatic polling jobs, public host endpoint, recurring payments, live acceptance or publication. The current API cannot recover a checkout with no locally established invoice ID. Test and production use the same endpoint; test mode is a caller assertion and only a dedicated test token may be used. PostgreSQL and concurrent-writer behavior are still unverified.

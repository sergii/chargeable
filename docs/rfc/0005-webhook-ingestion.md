# RFC-0005: Verified webhook ingestion

Status: draft implementation, CI pending.

Creem signs the original request body using HMAC-SHA256, sent in creem-signature. Verify before decoding using fixed-length constant-time comparison. Reject malformed signatures, oversized bodies, invalid JSON and explicit mode mismatches. A trusted configured adapter determines merchant and environment; distinct endpoint secrets are required for each scope. Some documented events omit mode.

Persist verified event receipts under a unique provider/mode/account/event ID. Exact redelivery returns the same receipt, conflicting signed content under the same ID raises an error. This is ingestion deduplication, not yet business-effect idempotency. Store an allowlisted projection plus a body SHA256 digest, not the original payload, email, name or arbitrary metadata. Unknown event types are retained for inspection but no effects are applied.

Host endpoint must supply raw request bytes, the signature and the correct configured adapter. Return HTTP 200 only after durable commit; return a non-200 on verification or storage failure. Do not log raw bodies, headers or secrets. No default public route is mounted yet. Limit request size at the server as well. No timestamp freshness window is imposed because documented retries/manual resend may be delayed.

Durable checkout correlation, transactional subscription processing, payment reconciliation, retry/replay policy and a host endpoint example are separate subsequent steps. No payment or access grant occurs in this PR. No live webhook acceptance.

Source: https://docs.creem.io/skills/creem-api/WEBHOOKS (2026-12-08).

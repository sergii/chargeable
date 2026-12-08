# Module map

Chargeable is a Rails-first modular monolith. The adapter packages are the extension boundary, not each domain module.

| Domain module | Ownership | Foundation status |
| --- | --- | --- |
| Checkout | Normalized checkout session and orchestration | Simulated session and hosted checkout implemented; durable attempt and correlation implemented |
| Providers | Registry, capabilities, contracts, fake provider | Implemented foundation |
| Catalog | Products, prices, plans and provider references | Minimal persistent catalog and price mapping implemented; plans and synchronization planned |
| Customers | Billing identity and external references | Persistent identity and scoped provider mappings implemented; webhook linking planned |
| Webhooks | Signature verification, receipts and event processing | Verified receipt ingestion implemented; effects planned |
| Subscriptions | Periods, lifecycle and subscription items | Registration, paid periods and cancellation implemented; reconciliation planned |
| Payments | Charges, refunds and payment state | One-time amount-based reconciliation implemented; refunds and settlement ledger planned |
| Invoicing | Invoice references, snapshots and credit notes | Planned |
| Entitlements | Feature grants and limits | Planned |
| Metering | Usage events and aggregation | Planned |
| Credits | Grants, consumption and balances | Planned |
| Licensing | License grants and activations | Planned |

Each domain stays inside the main gem. Provider-specific API calls and mappings belong to the adapter gem. Rails persistence, migrations, jobs and webhook ingestion belong to the core. No empty domain classes or speculative database schema are required in the foundation.

The independent package acceptance test builds three actual gem files, installs the main gem alone outside the checkout, boots a Rails host and exercises the fake provider. It then installs Mono without Creem, verifies amount-based checkout and fail-closed unsupported operations, and installs Creem to validate checkout correlation and subscription lifecycle offline. Both adapters coexist without registry collisions. Mono supports amount-based hosted checkout and authenticated payment reconciliation in test mode only; live acceptance is still pending. The standalone playground exercises the host HTTP boundary separately.

# Roadmap — local-first vertical slices
Each slice: requirements (technical or owner-approved), backend + client, tests, manual verification, commit/review. No hosted CI at present.

| Slice | Backend | Client | Acceptance |
|---|---|---|---|
| 00 Bootstrap | health endpoint and API test | SIGNAL package, adaptive status screen | clean local checks, real API call from Windows + browser |
| 01 Workspace foundation | configuration, database, migration baseline, error conventions | routing, localization, adaptive shell, settings | connection, resize, light/dark/system, Arabic/English |
| 02 Identity | users, sessions, authorization, organization membership, isolation | sign-in, session restoration, workspace selection | invalid credentials, expiry, cross-organization denial |
| 03 Documents baseline | metadata, authorization, storage interface, private object storage, validation | pick, upload, progress, list, secure download | synthetic file round-trip, deny unauthorized access, failure handling |
| 04 Business discovery — owner gate | no scope/contract schema or rules before confirmation | no final workflow screens before confirmation | agreed real workflow, examples, field list, invariants, lifecycle, acceptance tests |
| 05 Scope & contracts | implement agreed first business slice | implement matching screens | owner review and tests |

Defer PO, BOQ, invoices, claims, approvals engine, OCR, offline writes, production infrastructure until justified. Scope/contract discovery can begin during technical work; no domain assumptions become code before approval.

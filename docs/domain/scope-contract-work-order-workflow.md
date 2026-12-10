# ORDIX — Scope, contract and work order workflow
Date: 2026-12-10. Owner discussion; proposed technical design, not an implemented financial policy.

## Confirmed workflow
Scope → Contract → Work order → Invoice or payment certificate.
Keep the existing foundation and document library. Start business implementation with the scope catalog and contract register. Users with appropriate permissions add their own contracts and work orders. Scope catalog candidates are in docs/reference-data/telecom-egypt-scopes.v1.json; these are not an official exhaustive list. Preserve source wording and allow authorized catalog additions.

## Proposed records
- Scope: stable ID, code, Arabic/English label, optional classification, source, active flag. Catalog and organization-specific additions must be appropriately isolated.
- Contract: ID, organization ID, contract number (string), original scope ID, contract value (decimal), currency, date and linked contract documents. Fields other than number, value and scope are proposals pending owner review.
- Work order: ID, organization ID, contract ID, order number (string), actual execution scope ID, base value (decimal), currency, proposed date/site/region and documents. Original scope is derived from the referenced contract; actual scope defaults to it. Retain approved historical scope snapshots if later edits are allowed. Out-of-scope status follows the approved scope comparison rule; do not infer that a different sub-area necessarily qualifies until hierarchy rules are confirmed.
- Invoice/payment certificate: linked to work order(s) according to the later approved aggregation and billing rules. Do not duplicate contract scope manually. Preserve links to the source work and approved financial calculations.

## UX
1. Add contract: select scope from searchable catalog, enter contract number/value, optionally attach contract file (requiredness pending).
2. Add work order: select an existing contract by number, auto-display its original scope, default execution scope to original. Allow a different execution scope and display an out-of-scope indicator for review. Keep original and execution scope visible. Never change the contract's scope to accommodate an order.
3. Invoice/certificate: select existing work order(s), show inherited contract and scope information, apply only approved billing rules.

## Out-of-scope allowance
Owner mentioned a 5% allowance for out-of-scope work. Record this as a pending financial rule, not a universal automatic charge. Confirm eligibility, base (whole order, eligible lines or executed amount), calculation point, whether already included in order value, tax/rounding treatment and contractual overrides. Proposed versioned rule and calculation snapshot, with decimal amounts and explicit base, rate and resulting allowance; no posted calculation before approval.

## Integrity and acceptance tests
Enforce organization isolation on server, foreign-key consistency, scoped uniqueness after business review, no silent deletion of referenced scopes or contracts, audit financial changes, no cross-organization contract/order attachment. Test automatic scope inheritance, outside-scope selection without changing contract, and no automatic surcharge before rule approval. Preserve original documents and existing foundation. No main merge or production deployment.

## Next sequence
Scope catalog and selection → contract fields and register → work order fields and scope override → approved surcharge calculation → invoice/certificate rules. Database/API/UI implementations and integration tests remain pending; this document is a design checkpoint only.

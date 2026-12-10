# ORDIX — Current owner-approved implementation boundary
Date: 2026-12-10
This decision supersedes conflicting proposals in business-field-catalog-v2.md, scope-contract-work-order-workflow.md and older Optimum Claims references.

The owner explicitly limits the current product work to:
1. Scopes
2. Contracts
3. Work orders
4. Claims (المستخلصات)

A claim is the internal/sub-invoice in the owner's terminology. Do not create separate mandatory invoice and claim entities, sections or stages. The internal/sub-invoice number may be retained as a field where the source document has it; do not infer a separate lifecycle. Do not implement grouped claims or additional aggregation rules without owner direction. Existing foundation/document functionality stays intact.

Use the owner's handwritten field list as the primary input; use the old system only to learn relevant fields and verified business rules within these four sections. No materials, BOM, stock, execution management, independent invoice module, additional control center, or broader roadmap without express owner instruction. Contract item/rate Excel attachment remains within the contract requirements as requested; additional import/calculation scope should be bounded to the owner's needs. Preserve contract scope and actual work-order scope; 5% allowance eligibility/calculation remains conditional on verified contract evidence. Do not assume a universal surcharge.

Finish the four sections and stop for owner direction before expanding. This is a documentation correction only, not a schema change or new implementation.

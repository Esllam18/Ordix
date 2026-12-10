# ORDIX — business field catalog v2
2026-12-10. Owner's handwritten field list supersedes the preliminary field proposals where applicable. This is a specification update, not a schema migration or completed implementation. No private contract documents or amounts are committed.

## Owner-provided fields (transcription)
- Contract: number, name, customer (Telecom Egypt), type (handwriting reading to confirm), total value, original value, status, description, optional Excel of items. Existing scope and linked document requirements remain.
- Work order: parent contract, order number, title, project or place, value, governorate, area, duration, start/end dates. Inherit contract scope; support separately recorded actual execution scope and outside-scope classification.
- Payment certificate: number, work order, contract, internal invoice number, project, governorate, site, amount including tax.
No requiredness, actual status vocabulary, precise tax treatment, or calculation basis is inferred solely from the field list.

## Proposed extensions, not established Telecom Egypt requirements
### Contract
- Customer entity selected, default Telecom Egypt when appropriate; organization is our contractor tenant, not the customer.
- Separate agreement type (framework/unit-price/lump-sum/other) and work category (civil works/network implementation, fiber, transmission maintenance, reinstatement, other), from geographic scope. Editable lookup catalogs rather than hardcoded closed lists.
- Contract number as string, contract name, signed date, start/end, currency, original amount, original amount tax basis (unknown/exclusive/inclusive), approved amendments and current total. Do not overwrite original amount; do not infer existing contract_value semantics or silently backfill original amount. Any legacy import needs explicit mapping. Status configurable; separate contract lifecycle from expiration.
- Documents: signed contract, appendices/amendments, item workbook, other attachments. Use existing tenant-scoped document versions. Add contract detail tabs for overview, item register, orders, certificates, documents, history.
- BOQ/rate sheet: version, item code as string, description, unit, unit rate, contractual quantity when present, currency, effective date, source row, tax basis where documented. Optional quantities for framework/rate-only agreements. Import XLSX via preview, column mapping, validation, explicit confirmation; retain original file/version. No silent rate replacement, no macros, no fabricated rates.
### Work order
- Select contract by number + scope/name, retain stable contract ID and server-derived original scope; display customer and currency from contract.
- Own order number/title, project/site, governorate, area, actual execution scope, issue date, start/end and stated duration/unit (do not assume calendar/business days), order value and tax basis, optional work items, documents, status and notes.
- Scope mismatch triggers review, not automatic surcharge. Store explicit reviewed in/out/undetermined classification and evidence; scope boundaries may overlap.
- 5% allowance is owner-mentioned, unverified as a universal contractual rule. Later store approved rate/base/eligible items/timing and whether included already; no automatic amount until verified. Preserve amount and dates as issued, amendments separately. Do not auto-calculate duration or balance when inputs/basis are ambiguous.
### Payment certificate and invoice
- Certificate number, contract, linked work orders, internal invoice reference(s), project/governorate/site from orders unless documented override. Multiple orders may be grouped only under same contract for initial proposal, with line-level allocation and no duplicate billing. Cardinality of invoices to certificates remains open pending actual examples.
- Certificate date, period, type (interim/final/other proposed), status, preparer/reviewer, submission/approval dates and approved amount. Distinguish claimed from approved and paid. Separate invoice issue and tax authority status from certificate status.
- Lines: work order and BOQ/rate version, prior approved quantity, current quantity, cumulative quantity, unit/rate, current amount; support summary-only imported historical record without invented lines. Taxes, adjustments, retention, advance recovery, deductions, withholding, net payable and payments remain separate values, with approved rule and audit trail. Do not treat gross including VAT as cash received.
- Separate internal invoice number from e-invoice UUID/authority reference; optional issue date and official document status. No ETA integration in first slice. 
- No automatic 14% or 5%, financial posting, receipt allocation or statutory treatment before validation from actual contract and tax documentation.

## Research
Third-party tender listings demonstrate differing geographic partitions by activity, including transmission maintenance and reinstatement in Delta. They do not establish an exhaustive official master list or the internal work-order/certificate fields.
- https://bid-book.com/archive/tender/90906-تنفيذ-عملية-ابرام-اتفاقية-اطارية-لتنفيذ-اعمال-اعادة-الشئ-لاصله-بقطاع-تنفيذ-شبكات-وسط-وغرب-الدلتا
- https://arabtender.com/tenders/مناقصة-الشركة-المصرية-للاتصالات-لتنف-6/
- https://tenderseg.com/مناقصة-عامة-عن-عملية-لتنفيذ-اعمال-لصيانة-شبكات-تراسل-علي-مستوى-النطاقين
General construction certificate practice (not Telecom Egypt-specific): https://ta3mir.com/guides/mostakhlas
Official ETA invoice schema: https://sdk.invoicing.eta.gov.eg/documents/invoice-v1-0/ (internal document ID, purchase order reference optional, line items, tax and totals). Does not establish our internal certificate workflow.
No verified internal Telecom Egypt template or 5% allowance clause found in public search.

## Implementation sequence
1. Audit existing scope/contract migration and tests before expanding; keep existing work. Extend contract form and schema with owner fields, explicit legacy value mapping, customer, type/work category, status, description, attachment version and amendments.
2. Contract detail + BOQ versioned Excel import and validation.
3. Work orders with inherited contract and actual scope, dates, documents and review state.
4. Certificate and internal invoice draft flow with links and allocations.
5. Financial rule verification and approvals before calculations; test with sanitized actual examples.
All additions tenant-isolated and audited. No main merge, production resources, or real business data in public repo.
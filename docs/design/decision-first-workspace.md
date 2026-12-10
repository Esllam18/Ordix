# ORDIX — decision-first experience
2026-12-10. Proposed UX direction following owner request for an intelligent, distinctive display, not database CRUD. This is a design checkpoint, not implemented UI.
Business boundary: Scopes, Contracts, Work Orders, Claims only. Claim = internal/sub-invoice. Existing authentication, company selection, documents, preferences and permissions remain. Dashboard and analytics are views over these four sections, not additional commercial modules.

## Experience principles
- Show what needs action before raw data. Home combines actionable alerts, comparable financial coverage, contract health dimensions, upcoming dates, recent changes and links to evidence. No fabricated KPIs or unexplained health scores. If data is missing, explicitly show unavailable/partial and coverage.
- Progressive disclosure: portfolio overview -> selected contract -> selected PO -> selected claim -> source line/document. Preserve parent context and filters, offer breadcrumb and back navigation; no duplicated manual input of inherited data.
- Every financial indicator carries amount basis, currency, status inclusion, as-of date, numerator/denominator and drill-down. Never sum currencies or VAT-inclusive/exclusive values without verified normalization. Distinguish unallocated contract budget, issued PO value, claimed/approved amount and remaining PO capacity; none is collected cash.
- Alerts: entity, severity, observed amount/limit or deadline, why, evidence, suggested action, status. Show actual and predicted risk separately. Deduplicate by entity/rule/version. Click opens correct entity and affected field/line. No automatic commercial approvals or financial changes.
- Smart entry: context selection, core values, optional documents, review. Before save show delta, duplicate checks, scope/time review and financial/quantity warnings; server repeats validation transactionally. Unknown data is not zero. Risk overrides only under explicit approved policy and evidence. Identity uniqueness and cross-tenant constraints always block.
- Contract detail: overview, work orders, contract items/attachments, amendments and history, all within contract screen. PO detail: inherited contract context, scope and site, timeline, value changes, item allocation, claims, warnings. Claim detail: one operational claim, document, reviewed quantities/amounts, previous/current/cumulative, overrun and reasons. Scope detail: coverage, linked contracts and alerts; no arbitrary geographic containment.
- Forecast: only reliable dated comparable effective claim records; expose method, historical window, assumptions, confidence/insufficiency and scenarios. Prediction is not approval or physical progress.
- Visual system: SIGNAL graphite/olive, restrained semantic red/amber/green, high contrast, real Arabic RTL and English LTR, consistent typography, numbers legible, dense but not cramped desktop; mobile stacked summaries and full-width drill-down. Meaning never depends only on color. Responsive, keyboard accessible, loading/empty/error and partial-data states.
- No charts for decoration: timeline for dates, financial coverage bars, trend only with actual dated data, line-by-line overrun comparison. Keep sortable searchable register as secondary view for practical bulk navigation.
- Each section delivered as a vertical slice: schema/API + UI + calculation evidence + tests. Validate prior foundation and migrations on local environment before relying on them. No new module expansion. No production deploy, main merge, or private business files in public repo.

## Proposed execution
1. Define shared shell, decision summary, alert card, evidence drawer, contextual navigation and smart-entry review primitives; prototype using synthetic data only.
2. Complete scope catalog/coverage and contract fields and amendment semantics, then contract-first real UI and validations.
3. Work orders, parent selection, financial/time/scope impact review.
4. Claims, document/quantity review and comparison, contract/PO/claim drill-down.
5. Integrate actual computed alerts and evidence-based forecasts in existing four views; acceptance testing with sanitized fixtures. Stop at claims and ask owner for expansion direction.
No UI code is changed by this document. Existing scope reference migration remains untested.

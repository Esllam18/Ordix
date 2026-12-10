# ORDIX — claim workflow recovered from Optimum Claims
2026-12-10. User explicitly requested the previous system's statuses and approval workflow. Source: privately held OPTIMUM_CLAIMS_COMPANY_REBUILD_V33_FULL_SOURCE_2026-10-22.zip. Inspected cm_v6/assets/js/app.js lines 23–61 and 307–319, smart-ops.js lines 28–46 and 208–222, operations-control.js lines 240–254, api.js lines 239–251 and 305–316, functions/internal-invoice-service.js lines 99–118. Only default source configuration is known, not current deployed/customized Firebase settings. No private records or original archive committed.

1. تحت الإعداد / حصر الأعمال بالموقع — الموقع — 2 days — محضر الحصر
2. تحت الإعداد / إعداد المستخلص — المكتب الفني — 3 days — مسودة المستخلص
3. تحت الاعتماد / مشرف تنفيذ — مدير المشروع — 2 days — اعتماد المشرف
4. تحت الاعتماد / مدير تنفيذ — مدير المشروع — 2 days — اعتماد مدير التنفيذ
5. تحت المراجعة / مدير عام تنفيذ — الإدارة التنفيذية — 2 days — توقيع مدير عام التنفيذ
6. تحت المراجعة / مراجعة فنية — المكتب الفني — 4 days — مراجعة فنية
7. تحت المراجعة / مراجعة مالية — المراجعة المالية — 3 days — مراجعة مالية
8. تحت المراجعة / مدير عام تجاري — الإدارة التجارية — 2 days — اعتماد تجاري
9. تحت المراجعة / رئيس قطاع — رئاسة القطاع — 2 days — اعتماد رئيس القطاع
10. معتمد / مخازن ومشتريات — المخازن والمشتريات — 3 days — مراجعة المخازن والمشتريات
11. معتمد / المالية — المالية — 4 days — أمر صرف

The later smart-ops default has more specific owners than app.js fallback; adopt smart-ops default. Preserve legacy status labels. Default SLA is a target, not a legal deadline, and 29 days is a sum of targets, not a forecast. Stage 10/11 remain in the approved phase; neither implies payment received. No materials or purchasing module.

Legacy tracked assignee, priority (عاجل/مهم/عادي), stage entry time, next follow-up, last contact, required action, blocker and stage history. Legacy supported next-stage approval, return to previous with reason, request completion without changing stage, and evidence checks. Different source paths allow administrative overrides; do not copy bypasses. Later internal-invoice change service has independent approver for a change set; distinct from business workflow stages. Preserve separate recorded approval, actor, timestamp and evidence; do not claim four-eyes was required on every stage in legacy UI.

ORDIX boundary: one claim entity = internal/sub-invoice. Keep financial record inclusion status (draft/issued/approved/cancelled in existing schema) separate from workflow phase and stage. Do not auto-map issued to under approval or approved to paid. Map legacy internal_invoice_number to claim number, assignment_order_number and contract_number to linked parents. Legacy amount means before tax in api.js; do not use gross as substitute. Village/location requirement needs explicit PO mapping; no fabricated values. Legacy tracker/manager labels are reference only, not automatically mapped to owner/member. Required document categories are references, not proof of actual attachment. No auto approvals, no role escalation and no changes to existing claims or their totals.
Implementation this checkpoint: authenticated read-only template endpoint, pure helper/tests and reference display in claims UI. Stage assignment, version pinning, history, assignee authorization, evidence, approval/return/completion actions and overdue alerts are next implementation. Configurable/versioned templates to preserve existing claims when policies change. No full workflow designer, no separate modules. No migration in this checkpoint.
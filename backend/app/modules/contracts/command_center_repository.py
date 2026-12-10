from datetime import datetime
from zoneinfo import ZoneInfo
from sqlalchemy import text
from .repository import ContractRepository
from .command_center import command_center


class CommandCenterRepository(ContractRepository):
    def overview(self,actor,org,severity,entity,offset,limit):
        # Constant number of scoped queries, no per-record database calls.
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            def rows(sql):
                return [dict(r) for r in c.execute(text(sql),{"org":org}).mappings()]
            contracts=rows("SELECT t.id,t.contract_number,t.name,t.status,t.currency,t.amount_basis,t.contract_value,t.original_value,t.end_date,t.document_id,t.boq_document_id,"
                "t.contract_value-t.original_value-coalesce(a.net,0) AS opening_difference FROM contracts t "
                "LEFT JOIN (SELECT contract_id,sum(CASE WHEN direction='increase' THEN amount ELSE -amount END) AS net FROM contract_adjustments WHERE organization_id=:org GROUP BY contract_id) a ON a.contract_id=t.id "
                "WHERE t.organization_id=:org")
            orders=rows("SELECT id,contract_id,number,status,current_value,currency,amount_basis,end_date,scope_assessment FROM work_orders WHERE organization_id=:org")
            claims=rows("SELECT id,work_order_id,number,status,currency,claim_date,period_start,period_end,net_value,tax_value,gross_value,document_id,document_version,workflow_version,stage_id,stage_entered_at,workflow_completed_at,next_follow_up FROM claims WHERE organization_id=:org")
            items=rows("SELECT id,work_order_id,quantity,tolerance_percent FROM po_boq_items WHERE organization_id=:org")
            catalogs=rows("SELECT DISTINCT ON (work_order_id) work_order_id,fingerprint FROM po_boq_catalog_reviews WHERE organization_id=:org ORDER BY work_order_id,created_at DESC,id DESC")
            sets=rows("WITH latest AS (SELECT DISTINCT ON (claim_id) claim_id,revision,complete FROM claim_quantity_sets WHERE organization_id=:org ORDER BY claim_id,revision DESC) "
                "SELECT s.claim_id,s.complete,count(l.po_item_id) AS line_count FROM latest s LEFT JOIN claim_quantity_lines l ON l.organization_id=:org AND l.claim_id=s.claim_id AND l.revision=s.revision GROUP BY s.claim_id,s.complete")
            quantities=rows("WITH latest AS (SELECT claim_id,max(revision) AS revision FROM claim_quantity_sets WHERE organization_id=:org GROUP BY claim_id) "
                "SELECT l.po_item_id,sum(l.quantity) AS quantity FROM latest s JOIN claim_quantity_lines l ON l.organization_id=:org AND l.claim_id=s.claim_id AND l.revision=s.revision "
                "JOIN claims x ON x.organization_id=l.organization_id AND x.id=l.claim_id AND x.status IN ('issued','approved') GROUP BY l.po_item_id")
            allowances=rows("SELECT DISTINCT ON (claim_id) claim_id,claim_fingerprint,snapshot->>'scope_assessment' AS scope_assessment FROM claim_allowance_reviews WHERE organization_id=:org ORDER BY claim_id,revision DESC")
            return command_center(contracts,orders,claims,items,{r["work_order_id"]:r["fingerprint"] for r in catalogs},
                {r["claim_id"]:r for r in sets},{r["po_item_id"]:r["quantity"] for r in quantities},
                {r["claim_id"]:r for r in allowances},datetime.now(ZoneInfo("Africa/Cairo")),severity=severity,entity=entity,offset=offset,limit=limit)

from datetime import datetime
from zoneinfo import ZoneInfo
from sqlalchemy import text
from .repository import ContractRepository
from .predictive import overview


class PredictiveRepository(ContractRepository):
    def scenarios(self,actor,org):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            def rows(sql):
                return [dict(r) for r in c.execute(text(sql),{"org":org}).mappings()]
            contracts=rows("SELECT id,status FROM contracts WHERE organization_id=:org")
            orders=rows("SELECT id,contract_id,number,status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org")
            claims=rows("SELECT id,work_order_id,status,currency,claim_date,net_value,gross_value,workflow_version,stage_id,stage_entered_at,workflow_completed_at,next_follow_up FROM claims WHERE organization_id=:org")
            items=rows("SELECT id,work_order_id,code,unit,quantity,tolerance_percent FROM po_boq_items WHERE organization_id=:org")
            catalogs=rows("SELECT DISTINCT ON (work_order_id) work_order_id,fingerprint FROM po_boq_catalog_reviews WHERE organization_id=:org ORDER BY work_order_id,created_at DESC,id DESC")
            sets=rows("SELECT DISTINCT ON (claim_id) claim_id,complete FROM claim_quantity_sets WHERE organization_id=:org ORDER BY claim_id,revision DESC")
            lines=rows("WITH latest AS (SELECT claim_id,max(revision) AS revision FROM claim_quantity_sets WHERE organization_id=:org GROUP BY claim_id) "
                "SELECT l.claim_id,l.po_item_id,l.quantity FROM latest s JOIN claim_quantity_lines l ON l.organization_id=:org AND l.claim_id=s.claim_id AND l.revision=s.revision "
                "JOIN claims x ON x.organization_id=l.organization_id AND x.id=l.claim_id AND x.status IN ('issued','approved')")
            return overview(contracts,orders,claims,items,{r["work_order_id"]:r["fingerprint"] for r in catalogs},
                            {r["claim_id"]:r["complete"] for r in sets},lines,datetime.now(ZoneInfo("Africa/Cairo")))

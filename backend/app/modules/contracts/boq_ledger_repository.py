from uuid import uuid4
from hashlib import sha256
from hmac import compare_digest
import json
from decimal import Decimal
from sqlalchemy import text,bindparam,JSON
from sqlalchemy.exc import IntegrityError
from app.modules.organizations.team_domain import TeamConflict,TeamMissing
from .claim_repository import ClaimRepository
from .boq_preview_repository import BoqPreviewRepository
from .work_order_domain import number_key
from .quantity_ledger import compare_live
from .contract_quantity_allocation import catalog_fingerprint, compare_contract_items


class BoqLedgerRepository(ClaimRepository):
    @staticmethod
    def _item(row):
        return {k:(format(v,"f") if isinstance(v,Decimal) else v) for k,v in row.items()}

    @staticmethod
    def _table(kind):
        return {"contract":("contracts","contract_boq_items","contract_id"),"work-order":("work_orders","po_boq_items","work_order_id")}[kind]

    def _parent(self,c,org,kind,rid):
        table,_,_=self._table(kind)
        row=c.execute(text(f"SELECT * FROM {table} WHERE organization_id=:org AND id=:id"),{"org":org,"id":rid}).mappings().one_or_none()
        if row is None:
            raise TeamMissing()
        return row

    def items(self,actor,org,kind,rid,offset,limit):
        _,table,key=self._table(kind)
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            self._parent(c,org,kind,rid)
            rows=c.execute(text(f"SELECT * FROM {table} WHERE organization_id=:org AND {key}=:id ORDER BY source_sheet,source_row,id LIMIT :limit OFFSET :offset"),
                {"org":org,"id":rid,"limit":limit,"offset":offset}).mappings()
            return [self._item(r) for r in rows]

    def approve(self,actor,org,kind,rid,body):
        # Verify source bytes and exact row outside the write lock, then recheck pin.
        requested=[x.row for x in body.items]
        extracted=BoqPreviewRepository(self.engine).read_preview(actor,org,kind,rid,body.sheet,min(requested),max(requested),body.columns.model_dump())
        if (str(body.source_document_id),body.source_version,body.source_sha256)!=(extracted["document_id"],extracted["version"],extracted["sha256"]):
            raise TeamConflict()
        source={r["row"]:r for r in extracted["rows"]}
        _,table,key=self._table(kind)
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                parent=self._parent(c,org,kind,rid)
                if parent["boq_document_id"]!=str(body.source_document_id) or parent["boq_document_version"]!=body.source_version or parent["status"]=="cancelled":
                    raise TeamConflict()
                count=c.execute(text(f"SELECT count(*) FROM {table} WHERE organization_id=:org AND {key}=:id"),{"org":org,"id":rid}).scalar_one()
                if count+len(body.items)>2000:
                    raise TeamConflict()
                saved=[]
                for item in body.items:
                    raw=source.get(item.row)
                    if not raw or not raw["candidate"]:
                        raise TeamConflict()
                    code=number_key(item.code)
                    if len(code)>160:
                        raise TeamConflict()
                    vals=item.model_dump(exclude={"row","contract_item_id","tolerance_percent","tolerance_document_id"})
                    vals.update(organization_id=org,id=str(uuid4()),code_key=code,source_document_id=str(body.source_document_id),
                        source_version=body.source_version,source_sheet=body.sheet,source_row=item.row,
                        source_snapshot={"row":raw,"columns":body.columns.model_dump(),"sha256":body.source_sha256},actor_id=actor)
                    vals[key]=rid
                    if kind=="contract":
                        if item.contract_item_id is not None or item.tolerance_percent is not None:
                            raise TeamConflict()
                    else:
                        if not item.contract_item_id:
                            raise TeamConflict()
                        target=c.execute(text("SELECT * FROM contract_boq_items WHERE organization_id=:org AND contract_id=:cid AND id=:id"),
                            {"org":org,"cid":parent["contract_id"],"id":str(item.contract_item_id)}).mappings().one_or_none()
                        if target is None or target["code_key"]!=code or target["unit"].strip()!=item.unit.strip():
                            raise TeamConflict()
                        version=self._document_version(c,org,item.tolerance_document_id) if item.tolerance_document_id else None
                        vals.update(contract_id=parent["contract_id"],contract_item_id=str(item.contract_item_id),tolerance_percent=item.tolerance_percent,
                            tolerance_document_id=str(item.tolerance_document_id) if item.tolerance_document_id else None,tolerance_document_version=version)
                    cols=",".join(vals)
                    binds=",".join(":"+k for k in vals)
                    row=c.execute(text(f"INSERT INTO {table} ({cols}) VALUES ({binds}) RETURNING *").bindparams(bindparam("source_snapshot",type_=JSON)),vals).mappings().one()
                    self._event(c,actor,org,row["id"],"boq.item_reviewed")
                    saved.append(self._item(row))
                return saved
        except IntegrityError:
            raise TeamConflict() from None

    def parent_items(self,actor,org,oid,offset,limit):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            order=self._parent(c,org,"work-order",oid)
            rows=c.execute(text("SELECT * FROM contract_boq_items WHERE organization_id=:org AND contract_id=:cid ORDER BY source_sheet,source_row,id LIMIT :limit OFFSET :offset"),
                {"org":org,"cid":order["contract_id"],"limit":limit,"offset":offset}).mappings()
            return [self._item(r) for r in rows]

    def _quantity_data(self,c,org,oid):
        items=[dict(r) for r in c.execute(text("SELECT * FROM po_boq_items WHERE organization_id=:org AND work_order_id=:oid ORDER BY source_sheet,source_row,id"),{"org":org,"oid":oid}).mappings()]
        claims=[dict(r) for r in c.execute(text("SELECT id,status,revision FROM claims WHERE organization_id=:org AND work_order_id=:oid"),{"org":org,"oid":oid}).mappings()]
        sets=[dict(r) for r in c.execute(text(
            "SELECT DISTINCT ON (claim_id) * FROM claim_quantity_sets WHERE organization_id=:org AND work_order_id=:oid ORDER BY claim_id,revision DESC"),{"org":org,"oid":oid}).mappings()]
        lines=c.execute(text("SELECT l.claim_id,l.po_item_id,l.quantity FROM claim_quantity_lines l JOIN "
            "(SELECT claim_id,max(revision) AS revision FROM claim_quantity_sets WHERE organization_id=:org AND work_order_id=:oid GROUP BY claim_id) s "
            "ON s.claim_id=l.claim_id AND s.revision=l.revision WHERE l.organization_id=:org AND l.work_order_id=:oid"),{"org":org,"oid":oid}).mappings()
        return items,claims,{r["claim_id"]:r for r in sets},{(r["claim_id"],r["po_item_id"]):r["quantity"] for r in lines}

    def _report(self,c,org,oid,cid=None,proposal=None,complete=False):
        items,claims,sets,lines=self._quantity_data(c,org,oid)
        effective=[r["id"] for r in claims if r["status"] in ("issued","approved")]
        current=sets.get(cid)
        if cid is not None and proposal is None:
            proposal={iid:q for (claim,iid),q in lines.items() if claim==cid}
            complete=bool(current and current["complete"])
        ids={r["id"] for r in items}
        recorded={}
        for claim,iid in lines:
            recorded.setdefault(claim,set()).add(iid)
        coverage={k:bool(v["complete"] and ids==recorded.get(k,set())) for k,v in sets.items()}
        complete=bool(complete and ids==set(proposal or {})) if cid is not None else False
        report=compare_live(items,effective,coverage,lines,cid,proposal,complete)
        # Do not echo heavy raw workbook snapshots for every claim review.
        display_fields=("id","code","description","unit","quantity","rate","rate_basis","tolerance_percent","contract_item_id")
        report.update(work_order_id=oid,claim_id=cid,approved_items=[self._item({k:r[k] for k in display_fields}) for r in items],
            current_set=self._item(current) if current else None,
            current_lines=[{"po_item_id":iid,"quantity":format(q,"f")} for iid,q in (proposal or {}).items()],
            item_catalog_complete=self._catalog(c,org,oid)["complete"])
        return report

    def order_quantities(self,actor,org,oid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            self._parent(c,org,"work-order",oid)
            return self._report(c,org,oid)

    def claim_quantities(self,actor,org,cid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            row=self._get_claim(c,org,cid)
            return {**self._report(c,org,row["work_order_id"],cid),"claim_revision":row["revision"],"claim_status":row["status"]}

    def _quantity_plan(self,c,org,cid,body):
        row=self._get_claim(c,org,cid)
        if row["revision"]!=body.expected_revision or row["status"]=="cancelled":
            raise TeamConflict()
        version=self._document_version(c,org,body.evidence_document_id)
        proposal={str(x.po_item_id):x.quantity for x in body.lines}
        report=self._report(c,org,row["work_order_id"],cid,proposal,body.complete)
        ids={x["id"] for x in report["approved_items"]}
        if not proposal.keys()<=ids or (body.complete and (not ids or set(proposal)!=ids)):
            raise TeamConflict()
        # Completion certifies reviewed coverage of the claim, NOT that the entire PO catalog is imported.
        report["review_token"]=sha256(json.dumps({"org":org,"claim":cid,"body":body.model_dump(mode="json",exclude={"review_token"}),
            "version":version,"report":report},sort_keys=True,default=str).encode()).hexdigest()
        return row,version,report

    def preview_quantities(self,actor,org,cid,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.manage")
            return self._quantity_plan(c,org,cid,body)[2]

    def save_quantities(self,actor,org,cid,body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                row,version,report=self._quantity_plan(c,org,cid,body)
                if not body.review_token or not compare_digest(body.review_token,report["review_token"]):
                    raise TeamConflict()
                rev=row["revision"]+1
                params={"org":org,"claim":cid,"rev":rev,"oid":row["work_order_id"],"complete":body.complete,
                    "doc":str(body.evidence_document_id),"version":version,"reason":body.reason,"actor":actor}
                c.execute(text("INSERT INTO claim_quantity_sets (organization_id,claim_id,revision,work_order_id,complete,evidence_document_id,evidence_version,reason,actor_id) VALUES (:org,:claim,:rev,:oid,:complete,:doc,:version,:reason,:actor)"),params)
                if body.lines:
                    c.execute(text("INSERT INTO claim_quantity_lines (organization_id,claim_id,revision,po_item_id,work_order_id,quantity) VALUES (:org,:claim,:rev,:item,:oid,:qty)"),
                        [{**params,"item":str(x.po_item_id),"qty":x.quantity} for x in body.lines])
                self._change_claim(c,actor,org,row,"quantity_review",body.reason,{},str(body.evidence_document_id),version)
                return {**self._report(c,org,row["work_order_id"],cid),"claim_revision":rev,"claim_status":row["status"]}
        except IntegrityError:
            raise TeamConflict() from None


    def _catalog(self,c,org,oid):
        items=[dict(r) for r in c.execute(text("SELECT id,quantity FROM po_boq_items WHERE organization_id=:org AND work_order_id=:oid ORDER BY id"),{"org":org,"oid":oid}).mappings()]
        latest=c.execute(text("SELECT * FROM po_boq_catalog_reviews WHERE organization_id=:org AND work_order_id=:oid ORDER BY created_at DESC,id DESC LIMIT 1"),{"org":org,"oid":oid}).mappings().one_or_none()
        fingerprint=catalog_fingerprint(items)
        return {"fingerprint":fingerprint,"item_count":len(items),"unknown_quantity_count":sum(r["quantity"] is None for r in items),
                "complete":bool(items and latest and latest["fingerprint"]==fingerprint),
                "latest_review":dict(latest) if latest else None}

    def catalog_status(self,actor,org,oid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            self._parent(c,org,"work-order",oid)
            return self._catalog(c,org,oid)

    def certify_catalog(self,actor,org,oid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            order=self._parent(c,org,"work-order",oid)
            state=self._catalog(c,org,oid)
            if order["status"]=="cancelled" or not state["item_count"] or state["unknown_quantity_count"] or state["fingerprint"]!=body.fingerprint:
                raise TeamConflict()
            version=self._document_version(c,org,body.document_id)
            c.execute(text("INSERT INTO po_boq_catalog_reviews (organization_id,work_order_id,id,fingerprint,item_count,document_id,document_version,reason,actor_id) VALUES (:org,:oid,:id,:fingerprint,:count,:doc,:version,:reason,:actor)"),
                {"org":org,"oid":oid,"id":str(uuid4()),"fingerprint":state["fingerprint"],"count":state["item_count"],
                 "doc":str(body.document_id),"version":version,"reason":body.reason,"actor":actor})
            self._event(c,actor,org,oid,"boq.catalog_reviewed")
            return self._catalog(c,org,oid)

    def contract_quantity_allocation(self,actor,org,cid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            contract=self._parent(c,org,"contract",cid)
            items=[{**r,"currency":contract["currency"]} for r in c.execute(text("SELECT id,code,description,unit,quantity,rate,rate_basis FROM contract_boq_items WHERE organization_id=:org AND contract_id=:cid ORDER BY source_sheet,source_row,id"),{"org":org,"cid":cid}).mappings()]
            orders=[dict(r) for r in c.execute(text("SELECT id,number,status,currency FROM work_orders WHERE organization_id=:org AND contract_id=:cid ORDER BY number,id"),{"org":org,"cid":cid}).mappings()]
            po_items=[dict(r) for r in c.execute(text("SELECT id,work_order_id,contract_item_id,unit,quantity,rate,rate_basis FROM po_boq_items WHERE organization_id=:org AND contract_id=:cid ORDER BY work_order_id,id"),{"org":org,"cid":cid}).mappings()]
            reviews=c.execute(text("SELECT DISTINCT ON (r.work_order_id) r.work_order_id,r.fingerprint FROM po_boq_catalog_reviews r JOIN work_orders w ON w.organization_id=r.organization_id AND w.id=r.work_order_id WHERE r.organization_id=:org AND w.contract_id=:cid ORDER BY r.work_order_id,r.created_at DESC,r.id DESC"),{"org":org,"cid":cid}).mappings()
            return compare_contract_items(items,orders,po_items,{r["work_order_id"]:r["fingerprint"] for r in reviews})

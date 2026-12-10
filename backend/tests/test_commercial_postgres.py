"""Opt-in migration and commercial integration, isolated random schema on local DB."""
import os
from pathlib import Path
from uuid import uuid4
from datetime import date
from decimal import Decimal

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

from app.core.database import database_url
from app.modules.contracts.repository import ContractRepository
from app.modules.contracts.work_order_repository import WorkOrderRepository
from app.modules.contracts.claim_repository import ClaimRepository
from app.modules.contracts.command_center_repository import CommandCenterRepository
from app.modules.contracts.predictive_repository import PredictiveRepository
from app.modules.contracts.domain import ScopeInput, ContractInput, MetadataInput
from app.modules.contracts.work_order_domain import WorkOrderInput
from app.modules.contracts.claim_domain import ClaimInput
from app.modules.organizations.team_domain import TeamConflict, TeamDenied, TeamMissing

pytestmark = pytest.mark.skipif(os.environ.get("ORDIX_TEST_POSTGRES")!="1",reason="Local PostgreSQL integration opt-in")


def test_migrated_commercial_flow():
    url=make_url(database_url())
    assert url.host in ("127.0.0.1","localhost") and url.database=="ordix" and url.port==5434
    schema="ordix_test_"+uuid4().hex
    root=create_engine(url)
    engine=None
    org,other,actor,member,doc=[str(uuid4()) for _ in range(5)]
    try:
        with root.begin() as c:
            c.execute(text(f"CREATE SCHEMA {schema}"))
        engine=create_engine(url,connect_args={"options":f"-csearch_path={schema}"})
        cfg=Config(str(Path(__file__).resolve().parents[1]/"alembic.ini"))
        with engine.begin() as c:
            cfg.attributes["connection"]=c
            command.upgrade(cfg,"head")
        cfg.attributes.pop("connection",None)
        with engine.begin() as c:
            for uid in (actor,member):
                c.execute(text("INSERT INTO identity_users (id,email,display_name,password_hash,active,created_at) VALUES (:id,:email,'Test','unused',true,now())"),{"id":uid,"email":uid+"@example.test"})
            for oid in (org,other):
                c.execute(text("INSERT INTO organizations (id,name,active,created_at) VALUES (:id,'Test',true,now())"),{"id":oid})
            c.execute(text("INSERT INTO organization_memberships (organization_id,user_id,role,active) VALUES (:org,:actor,'owner',true),(:org,:member,'member',true),(:other,:actor,'owner',true)"),{"org":org,"other":other,"actor":actor,"member":member})
            c.execute(text("INSERT INTO documents (id,organization_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at,current_version,current_object_id) VALUES (:doc,:org,'test.pdf','application/pdf',1,:hash,:actor,now(),1,:doc)"),{"doc":doc,"org":org,"actor":actor,"hash":"0"*64})
            c.execute(text("INSERT INTO document_versions (organization_id,document_id,number,object_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at) VALUES (:org,:doc,1,:doc,'test.pdf','application/pdf',1,:hash,:actor,now())"),{"doc":doc,"org":org,"actor":actor,"hash":"0"*64})
        contracts=ContractRepository(engine)
        orders=WorkOrderRepository(engine)
        claims=ClaimRepository(engine)
        scope=contracts.create_scope(actor,org,ScopeInput(name_ar="نطاق اختبار"))
        contract=contracts.create_contract(actor,org,ContractInput(scope_id=scope["id"],contract_number="C-1",contract_value="1000",original_value="1000",amount_basis="before_tax",status="active"))
        cid=contract["id"]
        body=WorkOrderInput(contract_id=cid,number="PO-٠١",title="Test",current_value="600",status="issued",issue_date=date(2025,1,1),document_id=doc)
        with pytest.raises(TeamConflict):
            orders.create_order(actor,org,body)
        report=orders.preview(actor,org,body)
        assert report["can_save"]
        po=orders.create_order(actor,org,body.model_copy(update={"review_token":report["review_token"],"review_reason":"Reviewed"}))
        with pytest.raises(TeamConflict):
            orders.create_order(actor,org,body.model_copy(update={"review_token":report["review_token"],"review_reason":"Reviewed"}))
        no_doc=body.model_copy(update={"number":"PO-02","document_id":None})
        assert not orders.preview(actor,org,no_doc)["can_save"]
        with pytest.raises(TeamConflict):
            contracts.update_metadata(actor,org,cid,MetadataInput(expected_revision=0,reason="Cancel",status="cancelled"))
        draft=ClaimInput(work_order_id=po["id"])
        pr=claims.preview_claim(actor,org,draft)
        saved=claims.create_claim(actor,org,draft.model_copy(update={"review_token":pr["review_token"]}))
        assert saved["number"] is None and saved["stage_id"]=="under-execution"
        issued=ClaimInput(work_order_id=po["id"],number="01",claim_date=date(2025,1,2),net_value="100",tax_value="14",gross_value="114",status="issued",document_id=doc)
        pr=claims.preview_claim(actor,org,issued)
        result=claims.create_claim(actor,org,issued.model_copy(update={"review_token":pr["review_token"],"review_reason":"Reviewed"}))
        assert Decimal(orders.order_detail(actor,org,po["id"])["claim_metrics"]["remaining_value"])==500
        assert claims.claim_detail(actor,org,result["id"])["claim"]["number"]=="01"
        with pytest.raises(TeamDenied):
            claims.claim_detail(member,org,result["id"])
        with pytest.raises(TeamMissing):
            claims.claim_detail(actor,other,result["id"])
        overview=CommandCenterRepository(engine).overview(actor,org,"all","all",0,40)
        assert overview["claim_count"]==2 and overview["work_order_count"]==1
        assert PredictiveRepository(engine).scenarios(actor,org)["eligible_order_count"]==1
    finally:
        if engine is not None:
            engine.dispose()
        with root.begin() as c:
            c.execute(text(f"DROP SCHEMA IF EXISTS {schema} CASCADE"))
        root.dispose()

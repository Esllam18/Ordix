from uuid import UUID
from pydantic import BaseModel, ConfigDict
from fastapi import APIRouter, Depends, HTTPException, Query, Response

from app.core.database import get_engine
from app.modules.identity.router import current_user
from app.modules.identity.domain import User
from app.modules.organizations.team_domain import TeamDenied, TeamMissing, TeamConflict
from .domain import ScopeInput, ContractInput, AdjustmentInput, MetadataInput
from .repository import ContractRepository

router = APIRouter(prefix="/organizations/{organization_id}", tags=["contracts"])


def repository():
    return ContractRepository(get_engine())


def run(response, action):
    response.headers["Cache-Control"] = "no-store"
    try:
        return action()
    except (TeamDenied, TeamMissing):
        raise HTTPException(404, "Record or workspace unavailable", headers={"Cache-Control": "no-store"}) from None
    except TeamConflict:
        raise HTTPException(409, "Record already exists or conflicts", headers={"Cache-Control": "no-store"}) from None


@router.get("/scope-reference")
def reference(organization_id: UUID, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.reference(user.id, str(organization_id)))


@router.get("/scopes")
def scopes(organization_id: UUID, response: Response, offset: int = Query(0, ge=0, le=1000000),
           limit: int = Query(100, ge=1, le=100), user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.scopes(user.id, str(organization_id), offset, limit))


@router.post("/scopes/adopt")
def adopt(organization_id: UUID, response: Response, code: str | None = Query(None, min_length=1, max_length=64),
          user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.adopt(user.id, str(organization_id), code))


@router.post("/scopes", status_code=201)
def create_scope(organization_id: UUID, body: ScopeInput, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.create_scope(user.id, str(organization_id), body))


@router.get("/contracts")
def contracts(organization_id: UUID, response: Response, q: str = Query("", max_length=160),
              scope_id: UUID | None = None, offset: int = Query(0, ge=0, le=1000000),
              limit: int = Query(50, ge=1, le=100), user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.contracts(user.id, str(organization_id), q.strip(), str(scope_id) if scope_id else None, offset, limit))


@router.post("/contracts", status_code=201)
def create_contract(organization_id: UUID, body: ContractInput, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.create_contract(user.id, str(organization_id), body))


@router.get("/contract-portfolio")
def portfolio(organization_id: UUID, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response,lambda:repo.portfolio(user.id,str(organization_id)))


class AreaLinkInput(BaseModel):
    model_config=ConfigDict(extra="forbid")
    scope_id: UUID
    area_id: UUID


@router.get("/scope-area-links")
def area_links(organization_id: UUID, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response,lambda:repo.area_links(user.id,str(organization_id)))


@router.post("/scope-area-links",status_code=201)
def add_area_link(organization_id: UUID, body: AreaLinkInput, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response,lambda:repo.add_area_link(user.id,str(organization_id),str(body.scope_id),str(body.area_id)))


@router.get("/contracts/{contract_id}")
def detail(organization_id: UUID, contract_id: UUID, response: Response,
           user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.detail(user.id,str(organization_id),str(contract_id)))


@router.post("/contracts/{contract_id}/adjustments", status_code=201)
def adjustment(organization_id: UUID, contract_id: UUID, body: AdjustmentInput, response: Response,
               user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.add_adjustment(user.id,str(organization_id),str(contract_id),body))


@router.post("/contracts/{contract_id}/metadata")
def metadata(organization_id: UUID, contract_id: UUID, body: MetadataInput, response: Response,
             user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response, lambda: repo.update_metadata(user.id,str(organization_id),str(contract_id),body))


@router.post("/scope-area-links/remove")
def remove_area_link(organization_id: UUID, body: AreaLinkInput, response: Response, user: User = Depends(current_user), repo: ContractRepository = Depends(repository)):
    return run(response,lambda:repo.remove_area_link(user.id,str(organization_id),str(body.scope_id),str(body.area_id)))


from .work_order_domain import WorkOrderInput, WorkOrderAdjustment, WorkOrderTransition
from .work_order_repository import WorkOrderRepository


def work_order_repository():
    return WorkOrderRepository(get_engine())


@router.get("/work-orders")
def orders(organization_id: UUID,response: Response,contract_id: UUID | None=None,q: str=Query("",max_length=160),
           offset: int=Query(0,ge=0,le=1000000),limit: int=Query(50,ge=1,le=100),
           user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.orders(user.id,str(organization_id),str(contract_id) if contract_id else None,q.strip(),offset,limit))


@router.post("/work-orders/preview")
def preview_order(organization_id: UUID,body: WorkOrderInput,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.preview(user.id,str(organization_id),body))


@router.post("/work-orders",status_code=201)
def create_order(organization_id: UUID,body: WorkOrderInput,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.create_order(user.id,str(organization_id),body))


@router.get("/work-orders/{order_id}")
def order_detail(organization_id: UUID,order_id: UUID,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.order_detail(user.id,str(organization_id),str(order_id)))


@router.post("/work-orders/{order_id}/adjustments",status_code=201)
def order_adjustment(organization_id: UUID,order_id: UUID,body: WorkOrderAdjustment,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.adjust_order(user.id,str(organization_id),str(order_id),body))


@router.post("/work-orders/{order_id}/status")
def order_transition(organization_id: UUID,order_id: UUID,body: WorkOrderTransition,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.transition_order(user.id,str(organization_id),str(order_id),body))


@router.post("/work-orders/{order_id}/adjustments/preview")
def preview_adjustment(organization_id: UUID,order_id: UUID,body: WorkOrderAdjustment,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.preview_change(user.id,str(organization_id),str(order_id),body,"adjustment"))


@router.post("/work-orders/{order_id}/status/preview")
def preview_transition(organization_id: UUID,order_id: UUID,body: WorkOrderTransition,response: Response,user: User=Depends(current_user),repo: WorkOrderRepository=Depends(work_order_repository)):
    return run(response,lambda:repo.preview_change(user.id,str(organization_id),str(order_id),body,"status"))


from .claim_domain import ClaimInput
from .claim_repository import ClaimRepository


def claim_repository():
    return ClaimRepository(get_engine())


@router.get("/claims")
def claims(organization_id: UUID,response: Response,work_order_id: UUID | None=None,contract_id: UUID | None=None,
           q: str=Query("",max_length=160),offset: int=Query(0,ge=0,le=1000000),limit: int=Query(50,ge=1,le=100),
           user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.claims(user.id,str(organization_id),str(work_order_id) if work_order_id else None,q.strip(),offset,limit,str(contract_id) if contract_id else None))


@router.post("/claims/preview")
def preview_claim(organization_id: UUID,body: ClaimInput,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.preview_claim(user.id,str(organization_id),body))


@router.post("/claims",status_code=201)
def create_claim(organization_id: UUID,body: ClaimInput,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.create_claim(user.id,str(organization_id),body))


@router.get("/claim-workflow")
def claim_workflow(organization_id: UUID,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.workflow_catalog(user.id,str(organization_id)))


@router.get("/claim-types")
def claim_type_catalog(organization_id: UUID,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.type_catalog(user.id,str(organization_id)))


from .claim_domain import ClaimDraftUpdate, ClaimTrackingInput, ClaimWorkflowAction


@router.get("/claim-pipeline")
def claim_pipeline(organization_id: UUID,response: Response,work_order_id: UUID | None=None,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.pipeline(user.id,str(organization_id),str(work_order_id) if work_order_id else None))


@router.get("/claims/{claim_id}")
def claim_detail(organization_id: UUID,claim_id: UUID,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.claim_detail(user.id,str(organization_id),str(claim_id)))


@router.post("/claims/{claim_id}/draft/preview")
def claim_draft_preview(organization_id: UUID,claim_id: UUID,body: ClaimDraftUpdate,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.preview_draft(user.id,str(organization_id),str(claim_id),body))


@router.post("/claims/{claim_id}/draft")
def claim_draft_update(organization_id: UUID,claim_id: UUID,body: ClaimDraftUpdate,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.update_draft(user.id,str(organization_id),str(claim_id),body))


@router.post("/claims/{claim_id}/tracking")
def claim_tracking(organization_id: UUID,claim_id: UUID,body: ClaimTrackingInput,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.update_tracking(user.id,str(organization_id),str(claim_id),body))


@router.post("/claims/{claim_id}/workflow")
def claim_workflow_action(organization_id: UUID,claim_id: UUID,body: ClaimWorkflowAction,response: Response,user: User=Depends(current_user),repo: ClaimRepository=Depends(claim_repository)):
    return run(response,lambda:repo.workflow_action(user.id,str(organization_id),str(claim_id),body))


from typing import Literal
from .boq_preview_repository import BoqPreviewRepository


def boq_preview_repository():
    return BoqPreviewRepository(get_engine())


@router.get("/boq-preview/{kind}/{record_id}")
def boq_preview(organization_id: UUID,kind: Literal["contract","work-order"],record_id: UUID,response: Response,
                sheet: str | None=Query(None,max_length=128),first: int=Query(1,ge=1,le=100000),last: int=Query(30,ge=1,le=100000),
                code: str=Query("A",pattern="^[A-Z]{1,3}$"),description: str=Query("B",pattern="^[A-Z]{1,3}$"),
                unit: str=Query("C",pattern="^[A-Z]{1,3}$"),quantity: str=Query("D",pattern="^[A-Z]{1,3}$"),
                rate: str=Query("E",pattern="^[A-Z]{1,3}$"),total: str=Query("F",pattern="^[A-Z]{1,3}$"),
                user: User=Depends(current_user),repo: BoqPreviewRepository=Depends(boq_preview_repository)):
    columns=dict(code=code,description=description,unit=unit,quantity=quantity,rate=rate,total=total)
    return run(response,lambda:repo.read_preview(user.id,str(organization_id),kind,str(record_id),sheet,first,last,columns))


from .boq_ledger_domain import BoqApproval, QuantityReview, CatalogReview
from .boq_ledger_repository import BoqLedgerRepository


def boq_ledger_repository():
    return BoqLedgerRepository(get_engine())


@router.get("/boq-items/{kind}/{record_id}")
def boq_items(organization_id: UUID,kind: Literal["contract","work-order"],record_id: UUID,response: Response,
              offset: int=Query(0,ge=0,le=100000),limit: int=Query(100,ge=1,le=100),
              user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.items(user.id,str(organization_id),kind,str(record_id),offset,limit))


@router.post("/boq-items/{kind}/{record_id}",status_code=201)
def approve_boq_items(organization_id: UUID,kind: Literal["contract","work-order"],record_id: UUID,body: BoqApproval,response: Response,
                      user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.approve(user.id,str(organization_id),kind,str(record_id),body))


@router.get("/work-orders/{order_id}/contract-items")
def parent_boq_items(organization_id: UUID,order_id: UUID,response: Response,offset: int=Query(0,ge=0,le=100000),limit: int=Query(100,ge=1,le=100),
                     user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.parent_items(user.id,str(organization_id),str(order_id),offset,limit))


@router.get("/work-orders/{order_id}/quantities")
def order_quantities(organization_id: UUID,order_id: UUID,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.order_quantities(user.id,str(organization_id),str(order_id)))


@router.get("/claims/{claim_id}/quantities")
def claim_quantities(organization_id: UUID,claim_id: UUID,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.claim_quantities(user.id,str(organization_id),str(claim_id)))


@router.post("/claims/{claim_id}/quantities/preview")
def quantity_preview(organization_id: UUID,claim_id: UUID,body: QuantityReview,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.preview_quantities(user.id,str(organization_id),str(claim_id),body))


@router.post("/claims/{claim_id}/quantities")
def quantity_save(organization_id: UUID,claim_id: UUID,body: QuantityReview,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.save_quantities(user.id,str(organization_id),str(claim_id),body))


@router.get("/work-orders/{order_id}/boq-catalog")
def boq_catalog_status(organization_id: UUID,order_id: UUID,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.catalog_status(user.id,str(organization_id),str(order_id)))


@router.post("/work-orders/{order_id}/boq-catalog")
def certify_boq_catalog(organization_id: UUID,order_id: UUID,body: CatalogReview,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.certify_catalog(user.id,str(organization_id),str(order_id),body))


@router.get("/contracts/{contract_id}/quantity-allocation")
def contract_quantity_allocation(organization_id: UUID,contract_id: UUID,response: Response,user: User=Depends(current_user),repo: BoqLedgerRepository=Depends(boq_ledger_repository)):
    return run(response,lambda:repo.contract_quantity_allocation(user.id,str(organization_id),str(contract_id)))


from .allowance_domain import AllowanceRule, AllowanceReview
from .allowance_repository import AllowanceRepository


def allowance_repository():
    return AllowanceRepository(get_engine())


@router.get("/allowance-rules/{kind}/{record_id}")
def allowance_rules(organization_id: UUID,kind: Literal["contract","work-order"],record_id: UUID,response: Response,user: User=Depends(current_user),repo: AllowanceRepository=Depends(allowance_repository)):
    return run(response,lambda:repo.rules(user.id,str(organization_id),kind,str(record_id)))


@router.post("/allowance-rules/{kind}/{record_id}",status_code=201)
def add_allowance_rule(organization_id: UUID,kind: Literal["contract","work-order"],record_id: UUID,body: AllowanceRule,response: Response,user: User=Depends(current_user),repo: AllowanceRepository=Depends(allowance_repository)):
    return run(response,lambda:repo.add_rule(user.id,str(organization_id),kind,str(record_id),body))


@router.get("/claims/{claim_id}/allowances")
def claim_allowances(organization_id: UUID,claim_id: UUID,response: Response,user: User=Depends(current_user),repo: AllowanceRepository=Depends(allowance_repository)):
    return run(response,lambda:repo.claim_review(user.id,str(organization_id),str(claim_id)))


@router.post("/claims/{claim_id}/allowances/preview")
def preview_allowances(organization_id: UUID,claim_id: UUID,body: AllowanceReview,response: Response,user: User=Depends(current_user),repo: AllowanceRepository=Depends(allowance_repository)):
    return run(response,lambda:repo.preview_allowance(user.id,str(organization_id),str(claim_id),body))


@router.post("/claims/{claim_id}/allowances")
def save_allowances(organization_id: UUID,claim_id: UUID,body: AllowanceReview,response: Response,user: User=Depends(current_user),repo: AllowanceRepository=Depends(allowance_repository)):
    return run(response,lambda:repo.save_allowance(user.id,str(organization_id),str(claim_id),body))


from .command_center_repository import CommandCenterRepository


def command_center_repository():
    return CommandCenterRepository(get_engine())


@router.get("/command-center")
def command_center_overview(organization_id: UUID,response: Response,
    severity: Literal["all","high","warning","review"]="all",
    entity: Literal["all","contract","work_order","claim"]="all",
    offset: int=Query(0,ge=0,le=1000000),limit: int=Query(40,ge=1,le=100),
    user: User=Depends(current_user),repo: CommandCenterRepository=Depends(command_center_repository)):
    return run(response,lambda:repo.overview(user.id,str(organization_id),severity,entity,offset,limit))


from .predictive_repository import PredictiveRepository


def predictive_repository():
    return PredictiveRepository(get_engine())


@router.get("/predictive-insights")
def predictive_insights(organization_id: UUID,response: Response,user: User=Depends(current_user),repo: PredictiveRepository=Depends(predictive_repository)):
    return run(response,lambda:repo.scenarios(user.id,str(organization_id)))

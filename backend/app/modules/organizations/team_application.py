from app.modules.identity.application import normalize_email, InvalidAccount
from .team_domain import TeamRepository, TeamInvalid


class TeamService:
    def __init__(self, repository: TeamRepository):
        self.repository = repository

    def members(self, actor, org, offset, limit):
        return self.repository.members(actor, org, offset, limit)

    def add(self, actor, org, email):
        try:
            normalized = normalize_email(email)
        except InvalidAccount:
            raise TeamInvalid() from None
        return self.repository.add(actor, org, normalized)

    def set_active(self, actor, org, target, active):
        return self.repository.set_active(actor, org, target, active)

    def audit(self, actor, org, offset, limit):
        return self.repository.audit(actor, org, offset, limit)

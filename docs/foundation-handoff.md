# ORDIX foundation handoff
Working branch foundation/bootstrap. The foundation implementation is paused here for owner direction. Do not invent scope, contract, BOQ or payment certificate workflow. No new paid resources, hosted CI, production deployment or main merge.

Implemented on branch: responsive Flutter shell, SIGNAL identity, password and local-web Google login, organizations and memberships, owner-only team policy, document library with archive, folders, versions, batch uploads, image/PDF first-page previews and Office storage, optional R2 and local backup tools. Latest shell has grouped desktop navigation, quick section search and a company-aware overview with real session data (no fabricated statistics). Typography remains platform default until approved fonts are integrated. Quick search is section navigation, not a cross-data search.

## Required validation before expansion
1. Stop writers; back up existing DB and private objects before migrations. Do not overwrite old backup or delete volume.
2. Pull working branch, install dependencies, apply migrations through 0009, format Dart, run scripts/check.ps1 with ORDIX_TEST_POSTGRES=1.
3. Test login, Google callback, owner/member isolation, document upload/download/versions, mobile/desktop RTL/light/dark, navigation, and backup/restore drill.
4. Resolve any failures before merging. R2 remains optional and unverified live. No production readiness claim.
5. Discuss next workflow with owner before further implementation.

# Local development (Windows)
Verified bootstrap tooling: Flutter 3.41.9, Dart 3.11.5, Python 3.11.9. Native runners generated; Chrome live API smoke test passed. Windows C++ tooling and Android licenses remain pending.

## Prepare database and dependencies
From repository root:
```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements-dev.txt
powershell -ExecutionPolicy Bypass -File .\scripts\init-local.ps1
```
Docker starts PostgreSQL on 127.0.0.1:5434. The script creates an ignored .env once and runs Alembic. Keep .env for the lifetime of the local volume. No business tables yet. Never commit or share .env. Do not delete the volume to troubleshoot.

## Run
Separate PowerShell windows from repository root:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-api.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\start-web.ps1
```
API 8010, Chrome 7357. Health: /api/v1/health; readiness: /api/v1/readiness. Readiness checks that the database migration head set matches the repository migration heads. Windows runner: flutter run -d windows (C++ tools required). Android emulator default URL uses 10.0.2.2:8010, with Android licenses and debug networking required; physical devices require a reachable host. Do not publicly expose development services.

## Local quality gate
After Dart changes run dart format lib test within each Flutter package, review changes and commit. Run from repository root:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\check.ps1
```
Manual browser: verify both statuses, resize, switch theme in Settings, test unavailable database separately. English/Arabic and appearance are saved in device-local preferences. Verify by switching both, refreshing the same browser origin, and checking RTL at desktop and mobile widths. Final typography and native builds remain pending. No hosted CI. Existing httpx TestClient deprecation tracked; no change to validated API dependency versions in this slice. Newly introduced database dependencies remain to be resolved and tested locally. No real customer data or private documents.

## Local identity smoke test
Stop the API and client before pulling. Run init-local.ps1 again to apply 0002_identity, then run scripts/create-user.ps1 to create a synthetic local account (email and name prompts, hidden password confirmation). Restart the API and web. Login, reject wrong credentials, logout, and verify refresh requires login. Do not share credentials. See ADR 0004 for production blockers.

## Google web identity
See [google-login.md](google-login.md) for OAuth credentials, localhost setup and manual checks. Native Google sign-in is not included yet.

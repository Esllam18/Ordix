# Ordix
Order in every detail.

Adaptive business workspace. Flutter + FastAPI + PostgreSQL (planned for persistent data). SIGNAL visual identity.

## Local first
From PowerShell, run `./scripts/check.ps1` after creating the Python virtual environment and installing dependencies as described in docs/development.md. No hosted CI workflows are configured. Native Flutter runner generation and actual device validation are pending.

Start the API and Flutter client using docs/development.md. The first slice exposes a health endpoint and displays its result in an adaptive client. It is not authentication or database readiness.

Do not commit credentials, real customer data or documents to this public repository.

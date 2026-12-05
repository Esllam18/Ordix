# Google login — local web setup

In Google Cloud Console, create/select Ordix project. Configure Google Auth Platform Branding (app name, support and developer contact), Audience (External/Testing and add your own Google account as test user, if applicable). Create an OAuth client of type Web application. Authorized JavaScript origin: http://localhost:7357 (optional for server flow). Authorized redirect URI: http://localhost:8010/api/v1/auth/google/callback (exact).

In the ignored repository-root .env, append ORDIX_GOOGLE_CLIENT_ID and ORDIX_GOOGLE_CLIENT_SECRET. Never upload OAuth JSON files, client secrets, or .env; no Drive API access needed. Restart API after editing .env. Run init-local.ps1 to migrate to 0003_google_identity. Run start-api.ps1 and start-web.ps1, using the exact localhost web origin (not 127.0.0.1). Use a test Google account whose email is not already registered locally; a collision is intentionally refused.

Manual verification: click Continue with Google, select an allowed account, return to Workspace, sign out, sign in again and confirm same user ID. Cancel consent and verify error; verify password login remains possible. Refresh still requires login. No cloud credentials are provided in Git. Native platform Google support is pending. The API start script disables Uvicorn access logging locally so OAuth callback query codes are not logged.

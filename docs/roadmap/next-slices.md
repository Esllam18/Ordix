# ORDIX — current checkpoint and next slices

Working branch: foundation/bootstrap. Brand and local-web Google access code are committed, not yet locally validated. Existing developer device provides the quality gates; no hosted CI. No credentials or real company data in the public repository.

## Gate A — access and visual QA
- Install new Python dependencies, apply migration 0003, configure ignored local OAuth credentials per docs/google-login.md.
- Run local check.ps1; verify password and Google login, logout, denied/canceled flow, Arabic/English, dark/light and browser resizing.
- Native Windows/Android build, app icons, Google branding review and font choice remain pending. The selected ORDIX mark is integrated in Flutter and web/Android/Windows icon resources.
- Before releasing externally: secure deployment transport, throttling, session expiry/restore and provider configuration, explicit account-linking and provisioning policy.

## Gate B — identity and organizations
Implement authenticated user profile and session lifecycle, organization membership with invitation or operator provisioning, explicit tenant selection and role permissions. No privileges from Google email or account creation. Test tenant isolation, denied operations, disabled user, expired/revoked sessions, and wrong tenant. Both Flutter and backend in each slice.

## Gate C — workspace and documents
Improve responsive navigation, real empty states, shared forms, data registers with pagination, keyboard and accessibility checks. Add private S3-compatible storage adapter, metadata, scoped authorization, upload validation, safe preview, download and independent backup. Test local storage first; Cloudflare R2 credentials only when needed.

## Gate D — owner discovery
Stop before scope/contracts schema and business logic. Review the actual scope and contract process, examples, relationships, states and calculations with owner, then implement the first approved vertical slice. No invented BOQ or financial rules.

No unverified stage should be labeled complete.

## Implementation checkpoint — organization boundary
Migration 0004, membership-filtered list/detail APIs, local operator provisioning, authenticated profile view and responsive workspace selection are implemented on the working branch. New tests cover unauthorized/other-organization access, inactive membership, and narrow/wide UI plus no-membership state. All new tests await the owner's local run; Google credentials, native builds, Google branding and font QA remain outstanding. Next: authenticated membership administration, invitations or controlled provisioning, permission policy and audit events, hardened session lifecycle. No contract rules yet.

## Team slice checkpoint
Migration 0005 and owner-only team management, existing-account membership provisioning, scoped access toggle, activity log, and responsive client implemented. Role policy is fixed owner/member for now; custom role editor, invitations, full audit coverage and global session hardening remain pending. Tests added for API transport, UI, and opt-in local PostgreSQL integration; not yet executed. Next: verify current branch locally, then document storage foundation with explicit document permissions and tenant boundaries. No business scope/contract assumptions.

## Document checkpoint
Migration 0006, private local UUID storage, owner-only upload/list/download, content size/type/signature validation, SHA-256 download checks, audit, paginated adaptive UI and opt-in isolated PostgreSQL tests are committed. Verify local round trip before adding versioning, R2, malware controls, safe preview or large-file support. File picker/native saves and all new tests are pending local execution. No domain contract implementation yet.

## Library checkpoint
0008 folder hierarchy, scoped file moves, immutable document versions, historical downloads and associated Flutter controls committed. Integration and widget checks added; execution pending. Next: verify migration with a backup and complete local quality gate before batch upload, PDF preview, Office files and R2. No business contract logic yet.

## Batch and formats checkpoint
Sequential independent batch uploads (up to 20), per-file status including uncertain outcomes, DOCX/XLSX structural validation, and first-page PDF raster preview implemented. Local runtime still needs full verification. No Office rendering, byte-level progress, automatic retry, cloud storage or malware scanning. Next: private R2 adapter and verified backup/recovery, only after local smoke gate.

## Storage checkpoint
Migration 0009 and per-version local/R2 provider routing, private conditional writes, operator snapshot backup, checksum verification, scratch database restore drill and report-only reconciliation implemented. Live R2 credentials are not required for local work and have not been provisioned. Backup is unencrypted local-only; off-device encrypted retention, production restore and isolated preview/scanning remain pending. Tests are committed; local PostgreSQL and live R2 validation pending. Next gate: run accumulated local checks and redesign workspace navigation, typography, layouts, controls and account flows before owner discovery for Scope & Contracts. Do not implement guessed financial rules.

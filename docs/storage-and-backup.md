# Storage and backup (local development)
Default: ORDIX_STORAGE=local. Keep all real data out of the public repository. Migration 0009 records existing versions as local; new versions record their exact provider/account/bucket. No migration/copy to R2 occurs automatically. Configure R2 only when needed: a private bucket with public development URL and public custom domains disabled, dedicated bucket-scoped S3 object read/write token, and root ignored .env:
```dotenv
ORDIX_STORAGE=r2
ORDIX_R2_ACCOUNT_ID=...
ORDIX_R2_BUCKET=...
ORDIX_R2_ACCESS_KEY_ID=...
ORDIX_R2_SECRET_ACCESS_KEY=...
```
Restart API. Keep R2 settings even when new writes switch to local; old cloud versions still require that bucket. Do not rotate to a different account/bucket without a migration plan. Never share credentials. No public or presigned URLs; FastAPI authenticates every transfer. Standard R2 endpoint only (jurisdiction-specific endpoints not implemented). See https://developers.cloudflare.com/r2/examples/aws/boto3/ and https://developers.cloudflare.com/r2/api/s3/conditional-operations/ . Live R2 smoke test pending.

## Local backup
Stop API/client and all other writers for operational safety, leave PostgreSQL running. Apply 0009 first. From repo root:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\storage-maintenance.ps1 -Action create
powershell -ExecutionPolicy Bypass -File .\scripts\storage-maintenance.ps1 -Action verify -BackupPath ".local\backups\<backup-name>"
powershell -ExecutionPolicy Bypass -File .\scripts\storage-maintenance.ps1 -Action drill -BackupPath ".local\backups\<backup-name>"
powershell -ExecutionPolicy Bypass -File .\scripts\storage-maintenance.ps1 -Action reconcile
```
Create uses a shared exported PostgreSQL snapshot for a custom-format database dump and immutable version inventory. Each referenced object (including R2) is copied to the private backup directory and checked against stored digest. Partial directories are not completed backups. Verify checks dump and object SHA-256. Drill restores only a uniquely named scratch DB and checks metadata and migration revision; it then removes that scratch DB. It does not test application serving against restored storage or overwrite live data. Reconcile reads all referenced files and lists unreferenced canonical object candidates; never deletes. Run with writers stopped to reduce false positives. Temporary noncanonical files are ignored.
Backups contain sensitive account metadata, password hashes, session digests and all documents. They are NOT encrypted by this script; restrict local access and store encrypted off-device copies. Do not put in Git or share here. Actual disaster recovery procedure, session revocation on recovery, independent encrypted backup destination, retention and automated scheduling are pending. Restore to production is deliberately unsupported. No cloud credentials or live resources created.
Local storage uses atomic hard-link publication without overwrite; use NTFS or a supporting POSIX filesystem. The backup command requires the current migration head. For a pre-upgrade backup of an older schema, stop writers and separately dump the database and copy .local/documents before applying migrations. Verify those copies before upgrade.

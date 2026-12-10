$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv/Scripts/python.exe'
Push-Location (Join-Path $root 'backend')
try {
    & $python -m app.modules.organizations.create_organization
    if ($LASTEXITCODE -ne 0) { throw 'Organization provisioning did not complete' }
} finally { Pop-Location }

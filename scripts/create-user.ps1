$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv/Scripts/python.exe'
Push-Location (Join-Path $root 'backend')
try {
    & $python -m app.modules.identity.create_user
    if ($LASTEXITCODE -ne 0) { throw 'Local account creation failed' }
} finally { Pop-Location }

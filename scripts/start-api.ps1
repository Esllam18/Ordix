$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv/Scripts/python.exe'
Push-Location (Join-Path $root 'backend')
try {
    & $python -m uvicorn app.main:app --host 127.0.0.1 --port 8010 --no-access-log
    if ($LASTEXITCODE -ne 0) { throw 'Ordix API failed' }
} finally { Pop-Location }

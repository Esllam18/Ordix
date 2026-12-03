$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location (Join-Path $root 'apps/ordix_client')
try {
    flutter run -d chrome --web-hostname localhost --web-port 7357
    if ($LASTEXITCODE -ne 0) { throw 'Ordix web failed' }
} finally { Pop-Location }

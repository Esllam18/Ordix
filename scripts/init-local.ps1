$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'
if (!(Test-Path $envFile)) {
    $password = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    @(
        "ORDIX_DB_PASSWORD=$password"
        "ORDIX_DATABASE_URL=postgresql+psycopg://ordix:${password}@127.0.0.1:5434/ordix"
    ) | Set-Content -Path $envFile -Encoding ASCII
    Write-Host 'Created ignored local .env (do not share or commit).'
}
Push-Location $root
try {
    docker compose up -d --wait db
    if ($LASTEXITCODE -ne 0) { throw 'Ordix PostgreSQL startup failed' }
    $python = Join-Path $root '.venv/Scripts/python.exe'
    Push-Location (Join-Path $root 'backend')
    try {
        & $python -m alembic upgrade head
        if ($LASTEXITCODE -ne 0) { throw 'Ordix migrations failed' }
    } finally { Pop-Location }
} finally { Pop-Location }
Write-Host 'Ordix database initialized.'

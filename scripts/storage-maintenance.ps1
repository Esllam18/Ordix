param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('create','verify','drill','reconcile')]
    [string]$Action,
    [string]$BackupPath
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv/Scripts/python.exe'
if ($BackupPath) { $BackupPath = (Resolve-Path $BackupPath).Path }
Push-Location (Join-Path $root 'backend')
try {
    if ($BackupPath) {
        & $python -m app.modules.documents.backup $Action $BackupPath
    } else {
        & $python -m app.modules.documents.backup $Action
    }
    if ($LASTEXITCODE -ne 0) { throw 'Storage maintenance failed' }
} finally { Pop-Location }

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed: $LASTEXITCODE" }
}
$python = Join-Path $root '.venv/Scripts/python.exe'
if (!(Test-Path $python)) { throw 'Create the Python venv and install requirements first (docs/development.md).' }
Push-Location (Join-Path $root 'backend')
try { Invoke-Checked $python @('-m','pytest','-q') } finally { Pop-Location }
foreach ($package in @('packages/design_system','apps/ordix_client')) {
    Push-Location (Join-Path $root $package)
    try {
        Invoke-Checked 'flutter' @('pub','get')
        Invoke-Checked 'dart' @('format','--output=none','--set-exit-if-changed','lib','test')
        Invoke-Checked 'flutter' @('analyze')
        Invoke-Checked 'flutter' @('test')
    } finally { Pop-Location }
}
Write-Host 'Local automated quality gates passed. Manual smoke tests still required.'

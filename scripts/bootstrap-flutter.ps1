$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'apps/ordix_client'
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("ordix-" + [guid]::NewGuid())
try {
    flutter create --no-pub --project-name ordix_client --org com.ordix --platforms=android,windows,web $temp
    if ($LASTEXITCODE -ne 0) { throw 'Flutter runner generation failed' }
    foreach ($name in @('android','windows','web','.metadata')) {
        $destination = Join-Path $app $name
        if (!(Test-Path $destination)) {
            Copy-Item (Join-Path $temp $name) $destination -Recurse
        }
    }
} finally {
    if (Test-Path $temp) { Remove-Item $temp -Recurse -Force }
}
Write-Host 'Runners generated; review before committing.'

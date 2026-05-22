$ErrorActionPreference = 'Stop'
$repoBase = 'C:\Share\customizations\src\aras-vendor-sync'

Write-Host "Files deployed at ${repoBase}:"
Get-ChildItem $repoBase -Recurse -File | Select-Object FullName, Length | Format-Table -AutoSize

$cfgDir = "$env:ProgramData\AarasVendorSync"
$cfg = Join-Path $cfgDir 'config.json'
$logs = Join-Path $cfgDir 'logs'
New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
New-Item -ItemType Directory -Path $logs -Force | Out-Null

if (-not (Test-Path $cfg)) {
    @{
        aras = @{
            url          = 'https://plm.robotics-centre.com/InnovatorServer'
            database     = 'InnovatorSolutions'
            username     = 'mcp-service'
            password_md5 = 'bc1757c61c8cb14d1b1e42b421aad419'
        }
        log = @{
            directory        = $logs
            event_log_source = 'AarasVendorSync'
        }
        limits = @{
            max_rows_per_run = 500
        }
    } | ConvertTo-Json -Depth 4 | Set-Content -Path $cfg -Encoding UTF8
    Write-Host "Wrote $cfg"
    icacls $cfg /inheritance:r /grant 'Administrators:F' 'SYSTEM:F' | Out-Null
} else {
    Write-Host "Config exists at $cfg"
}

Write-Host ''
Write-Host '=== Manual DryRun ==='
$psExe = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $psExe) { $psExe = Get-Command powershell }
& $psExe.Source -NoProfile -ExecutionPolicy Bypass -File "$repoBase\src\Refresh-VendorPricing.ps1" -ConfigPath $cfg -DryRun

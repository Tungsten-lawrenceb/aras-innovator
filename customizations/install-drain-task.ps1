$ErrorActionPreference = 'Stop'
$installer = 'C:\Share\customizations\src\aras-vendor-sync\scripts\Install-DatasheetDrainTask.ps1'
$psExe = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $psExe) { $psExe = Get-Command powershell }
& $psExe.Source -NoProfile -ExecutionPolicy Bypass -File $installer
Write-Host ''
Write-Host '=== Task state ==='
Get-ScheduledTask -TaskName 'aras-datasheet-drain' | Select-Object TaskName, State | Format-List

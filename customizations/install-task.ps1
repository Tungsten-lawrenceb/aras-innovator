$ErrorActionPreference = 'Stop'
$installer = 'C:\Share\customizations\src\aras-vendor-sync\scripts\Install-ScheduledTask.ps1'
$psExe = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $psExe) { $psExe = Get-Command powershell }
& $psExe.Source -NoProfile -ExecutionPolicy Bypass -File $installer
Write-Host ''
Write-Host '=== Task info ==='
Get-ScheduledTask -TaskName 'aras-vendor-sync' | Select-Object TaskName, State, Description | Format-List
Get-ScheduledTask -TaskName 'aras-vendor-sync' | Select-Object -ExpandProperty Triggers | Format-Table -AutoSize

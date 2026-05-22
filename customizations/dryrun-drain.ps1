$cfg = "$env:ProgramData\AarasVendorSync\config.json"
$script = 'C:\Share\customizations\src\aras-vendor-sync\src\Drain-DatasheetQueue.ps1'
$psExe = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $psExe) { $psExe = Get-Command powershell }
& $psExe.Source -NoProfile -ExecutionPolicy Bypass -File $script -ConfigPath $cfg -DryRun -Limit 5

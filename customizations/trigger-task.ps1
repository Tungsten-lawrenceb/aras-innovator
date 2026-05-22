$ErrorActionPreference = 'Stop'
Write-Host "Triggering scheduled task aras-vendor-sync..."
Start-ScheduledTask -TaskName 'aras-vendor-sync'
# Wait for it to complete (poll every 2s for up to 2 min)
$deadline = (Get-Date).AddMinutes(2)
do {
    Start-Sleep -Seconds 2
    $info = Get-ScheduledTaskInfo -TaskName 'aras-vendor-sync'
    $state = (Get-ScheduledTask -TaskName 'aras-vendor-sync').State
    Write-Host "  state=$state lastResult=$($info.LastTaskResult) lastRun=$($info.LastRunTime)"
} while ($state -eq 'Running' -and (Get-Date) -lt $deadline)
Write-Host ""
Write-Host "=== Last 15 lines of today's log ==="
$logPath = "$env:ProgramData\AarasVendorSync\logs\$((Get-Date).ToString('yyyy-MM-dd')).log"
if (Test-Path $logPath) {
    Get-Content $logPath -Tail 15
} else {
    Write-Host "No log yet at $logPath"
}

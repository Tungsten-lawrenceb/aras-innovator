Write-Host "Triggering aras-datasheet-drain..."
Start-ScheduledTask -TaskName 'aras-datasheet-drain'
$deadline = (Get-Date).AddSeconds(60)
do {
    Start-Sleep -Seconds 2
    $state = (Get-ScheduledTask -TaskName 'aras-datasheet-drain').State
} while ($state -eq 'Running' -and (Get-Date) -lt $deadline)
$info = Get-ScheduledTaskInfo -TaskName 'aras-datasheet-drain'
Write-Host "state=$state lastResult=$($info.LastTaskResult) lastRun=$($info.LastRunTime)"
Write-Host ''
Write-Host '=== Tail of today drain log ==='
$log = "$env:ProgramData\AarasVendorSync\logs\$((Get-Date).ToString('yyyy-MM-dd'))-drain.log"
if (Test-Path $log) { Get-Content $log -Tail 15 }

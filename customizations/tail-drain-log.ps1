$today = Get-Date -Format 'yyyy-MM-dd'
$log = "C:\ProgramData\AarasVendorSync\logs\$today-drain.log"
if (Test-Path $log) {
    Write-Host "=== $log (tail 40) ==="
    Get-Content $log -Tail 40
} else {
    Write-Host "no log yet at $log"
    Get-ChildItem 'C:\ProgramData\AarasVendorSync\logs\' -Filter '*-drain.log' |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 3 Name, LastWriteTime
}

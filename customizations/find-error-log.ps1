$ServerLogs = "C:\Program Files (x86)\Aras\Innovator\Innovator\Server\logs"
Get-ChildItem -Path $ServerLogs -Filter "*.log" | Where-Object { $_.Length -gt 1000 } | Sort-Object LastWriteTime -Descending | Select-Object -First 3 FullName, Length | Format-List

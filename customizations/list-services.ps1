Get-Service | Where-Object { $_.DisplayName -match 'Aras|Innovator' } | Select-Object Name, DisplayName, Status | Format-Table -AutoSize

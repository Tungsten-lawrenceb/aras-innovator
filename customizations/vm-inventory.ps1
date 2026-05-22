Write-Output '---windows---'
(Get-CimInstance Win32_OperatingSystem).Caption
Write-Output '---python---'
$py = Get-Command python -ErrorAction SilentlyContinue
if ($py) { python --version } else { Write-Output 'not installed' }
$pyl = Get-Command py -ErrorAction SilentlyContinue
if ($pyl) { py --version } else { Write-Output 'py launcher not installed' }
Write-Output '---dotnet---'
dotnet --list-runtimes 2>$null | Select-String 'Microsoft.NETCore'
Write-Output '---aras services---'
Get-Service | Where-Object { $_.Name -match 'Aras|Method|Innovator' } | Select-Object Name, Status, DisplayName | Format-Table -AutoSize
Write-Output '---scheduled tasks---'
Get-ScheduledTask | Where-Object { $_.TaskName -match 'aras|mcp|datasheet|vendor|price' } | Select-Object TaskName, State | Format-Table -AutoSize

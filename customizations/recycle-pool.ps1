$name = 'Aras Innovator AppPool ASP.NET Core'
Restart-WebAppPool $name
Start-Sleep -Seconds 3
(Get-WebAppPoolState $name).Value

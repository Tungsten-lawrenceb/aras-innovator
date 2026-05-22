$root = "C:\Program Files (x86)\Aras"
if (-not (Test-Path $root)) { $root = "C:\Aras" }
Get-ChildItem -Path $root -Filter "*.log" -Recurse -ErrorAction SilentlyContinue |
  Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-5) } |
  Sort-Object LastWriteTime -Descending | Select-Object -First 5 FullName, Length, LastWriteTime | Format-List

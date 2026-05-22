$cutoff = (Get-Date).AddMinutes(-20)
Get-ChildItem -Path C:\Share\logs -Recurse -File | Where-Object { $_.LastWriteTime -gt $cutoff } | Sort-Object LastWriteTime -Descending | Select-Object -First 12 FullName, Length, LastWriteTime | Format-List

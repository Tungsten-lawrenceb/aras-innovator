$base = 'http://localhost/InnovatorServer'
$paths = @('/vault/odata/$metadata', '/vault/', '/vault/vaultserver.aspx', '/Server/Vault/odata/$metadata', '/Vault/odata/$metadata')
foreach ($p in $paths) {
  $url = $base + $p
  $code = (curl.exe -s -o NUL -w '%{http_code}' $url)
  Write-Host "$p -> $code"
}
Write-Host '---vault subdir on disk---'
Get-ChildItem 'C:\Program Files (x86)\Aras\Innovator\Innovator\Server' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'vault|Vault' } | Select-Object -ExpandProperty Name

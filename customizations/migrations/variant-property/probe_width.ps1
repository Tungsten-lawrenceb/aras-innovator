$f = "C:\Program Files (x86)\Aras\Innovator\Innovator\Client\jsBundles\chunk-IOBJX4YT.es.js"
$content = Get-Content $f -Raw

# Find every instance of display_length in code, show a window around it
$idx = 0
$count = 0
while ($count -lt 12) {
    $idx = $content.IndexOf("display_length", $idx)
    if ($idx -lt 0) { break }
    $start = [Math]::Max(0, $idx - 200)
    $len = [Math]::Min(450, $content.Length - $start)
    Write-Host "----- offset $idx -----"
    Write-Host $content.Substring($start, $len)
    Write-Host ""
    $idx = $idx + 14
    $count++
}

# Look at how display_length / width are used in the form-rendering JS
$files = @(
    "C:\Program Files (x86)\Aras\Innovator\Innovator\Client\jsBundles\re.views.es.js",
    "C:\Program Files (x86)\Aras\Innovator\Innovator\Client\jsBundles\chunk-IOBJX4YT.es.js"
)

foreach ($f in $files) {
    if (-not (Test-Path $f)) { continue }
    Write-Host "=== $f ==="
    $matches = Select-String -Path $f -Pattern "display_length" -SimpleMatch -AllMatches
    $count = 0
    foreach ($m in $matches) {
        if ($count -ge 8) { break }
        $line = $m.Line
        $idx = $line.IndexOf("display_length")
        $start = [Math]::Max(0, $idx - 80)
        $len = [Math]::Min(300, $line.Length - $start)
        $snippet = $line.Substring($start, $len)
        Write-Host "[$($m.LineNumber)] ...$snippet..."
        $count++
    }
}

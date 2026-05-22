# Find dropdown-specific width handling in render JS
$f = "C:\Program Files (x86)\Aras\Innovator\Innovator\Client\jsBundles\chunk-IOBJX4YT.es.js"
if (-not (Test-Path $f)) { Write-Host "Missing $f"; exit }

# Strings of interest related to dropdown/select sizing
$patterns = @("filterable_list", "field_type", "dropdown", '"select"', "width:.*?px", "\.width=")
foreach ($p in $patterns) {
    Write-Host "=== pattern: $p ==="
    $matches = Select-String -Path $f -Pattern $p -AllMatches | Select-Object -First 5
    foreach ($m in $matches) {
        $line = $m.Line
        $idx = $line -split $p
        # Just show 250 chars around the first occurrence
        $startIdx = ([Regex]$p).Match($line).Index
        if ($startIdx -lt 0) { continue }
        $start = [Math]::Max(0, $startIdx - 80)
        $len = [Math]::Min(280, $line.Length - $start)
        Write-Host "  ...$($line.Substring($start, $len))..."
    }
}

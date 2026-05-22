# Aras backup -- transaction log backups for InnovatorSolutions
# Runs as SYSTEM via Task Scheduler every 15 min
# Path 1: BACKUP LOG TO DISK (local, primary chain - truncates log)
# Path 2: PowerShell Invoke-RestMethod PUT uploads the .trn file to Azure Blob
#         (can't use a second BACKUP LOG TO URL because log was just truncated)

$ErrorActionPreference = 'Stop'

$Database         = 'InnovatorSolutions'
$Instance         = 'localhost\SQLEXPRESS'
$BackupRoot       = 'C:\Backups\Aras'
$LogBackupDir     = Join-Path $BackupRoot 'Log'
$FullDir          = Join-Path $BackupRoot 'Full'
$LogDir           = Join-Path $BackupRoot 'Logs'
$EvtSource        = 'ArasBackup'
$AzureContainerUrl = 'https://arasbackuprc41782.blob.core.windows.net/aras-backups'
$SasFile          = 'C:\Scripts\azure-sas.config'

$ts        = Get-Date -Format 'yyyyMMdd_HHmmss'
$trnName   = "{0}_LOG_{1}.trn" -f $Database, $ts
$trnLocal  = Join-Path $LogBackupDir $trnName
$trnUrl    = "$AzureContainerUrl/$trnName"
$logFile   = Join-Path $LogDir ("backup-log_{0}.log" -f (Get-Date -Format 'yyyyMMdd'))

function Write-Log {
    param([string]$Msg, [string]$Level = 'INFO')
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$Level] $Msg"
    $line | Add-Content -Path $logFile
}

function Invoke-Sql {
    param([string]$Query)
    $out = & sqlcmd -S $Instance -E -b -Q $Query 2>&1
    $rc  = $LASTEXITCODE
    foreach ($line in $out) { Write-Log ("  " + $line) }
    return $rc
}

function Upload-ToAzure {
    param([string]$LocalFile, [string]$BlobUrl)
    if (-not (Test-Path $SasFile)) { throw "SAS config not found: $SasFile" }
    $sas = (Get-Content $SasFile -Raw).Trim()
    $uri = "$BlobUrl`?$sas"
    $headers = @{
        'x-ms-blob-type' = 'BlockBlob'
        'x-ms-version'   = '2024-08-04'
    }
    Invoke-RestMethod -Uri $uri -Method Put -InFile $LocalFile `
                      -Headers $headers -ContentType 'application/octet-stream' | Out-Null
    # Verify via HEAD
    $head = Invoke-WebRequest -Uri $uri -Method Head -ErrorAction Stop
    return [int]$head.Headers['Content-Length']
}

$existingFull = Get-ChildItem -Path $FullDir -Filter ("{0}_FULL_*.bak" -f $Database) -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $existingFull) {
    Write-Log "No full backup found; skipping log backup until a full has been taken" 'WARN'
    exit 0
}

try {
    # Path 1: local log backup (the canonical chain)
    $sql = "BACKUP LOG [$Database] TO DISK = N'$trnLocal' WITH INIT, FORMAT, NAME = N'${Database}-Log', CHECKSUM"
    $rc = Invoke-Sql $sql
    if ($rc -ne 0) { throw "BACKUP LOG failed (rc=$rc)" }

    $rc = Invoke-Sql "RESTORE VERIFYONLY FROM DISK = N'$trnLocal' WITH CHECKSUM"
    if ($rc -ne 0) { throw "Local VERIFYONLY failed (rc=$rc)" }

    $localSize = (Get-Item $trnLocal).Length
    $sz = [math]::Round($localSize / 1MB, 2)
    Write-Log ("Local log backup OK: {0} ({1} MB)" -f $trnName, $sz)

    # Path 2: Azure upload via PowerShell
    $azureSize = Upload-ToAzure -LocalFile $trnLocal -BlobUrl $trnUrl
    if ($azureSize -ne $localSize) {
        throw "Azure upload size mismatch: local=$localSize azure=$azureSize"
    }
    Write-Log ("Azure upload OK: {0} ({1} MB matches local)" -f $trnName, $sz) 'OK'

    $cutoffDays = 14
    Get-ChildItem -Path $LogDir -Filter "backup-log_*.log" -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$cutoffDays) } |
        Remove-Item -Force

    exit 0
}
catch {
    Write-Log ("ERROR: " + $_.Exception.Message) 'ERR'
    try {
        Write-EventLog -LogName Application -Source $EvtSource -EntryType Error -EventId 5002 `
            -Message ("Aras log backup failed: " + $_.Exception.Message + ". See " + $logFile)
    } catch { }
    exit 1
}

# Aras backup -- daily FULL of InnovatorSolutions, master, msdb
# Runs as SYSTEM via Task Scheduler at 01:00
# Path 1: BACKUP TO DISK (local, primary chain)
# Path 2: BACKUP TO URL WITH COPY_ONLY (Azure, supplementary)
# Both must succeed for the run to succeed.

$ErrorActionPreference = 'Stop'

$Instance         = 'localhost\SQLEXPRESS'
$BackupRoot       = 'C:\Backups\Aras'
$FullDir          = Join-Path $BackupRoot 'Full'
$LogBackupDir     = Join-Path $BackupRoot 'Log'
$LogDir           = Join-Path $BackupRoot 'Logs'
$RetentionDays    = 14
$EvtSource        = 'ArasBackup'
$AzureContainerUrl = 'https://arasbackuprc41782.blob.core.windows.net/aras-backups'

$UserDBs   = @('InnovatorSolutions')
$SystemDBs = @('master','msdb')

$runTs   = Get-Date -Format 'yyyyMMdd_HHmmss'
$logFile = Join-Path $LogDir "backup-full_${runTs}.log"

function Write-Log {
    param([string]$Msg, [string]$Level = 'INFO')
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$Level] $Msg"
    $line | Add-Content -Path $logFile
    Write-Host $line
}

function Invoke-Sql {
    param([string]$Query)
    $out = & sqlcmd -S $Instance -E -b -Q $Query 2>&1
    $rc  = $LASTEXITCODE
    foreach ($line in $out) { Write-Log ("  " + $line) }
    return $rc
}

function Backup-OneDb {
    param([string]$Db)
    $ts       = Get-Date -Format 'yyyyMMdd_HHmmss'
    $bakName  = "{0}_FULL_{1}.bak" -f $Db, $ts
    $bakLocal = Join-Path $FullDir $bakName
    $bakUrl   = "$AzureContainerUrl/$bakName"

    # --- Path 1: local backup ---
    Write-Log ("[{0}] local backup -> {1}" -f $Db, $bakLocal)
    $sqlLocal = "BACKUP DATABASE [$Db] TO DISK = N'$bakLocal' WITH INIT, FORMAT, NAME = N'${Db}-Full', CHECKSUM, STATS = 25"
    $rc = Invoke-Sql $sqlLocal
    if ($rc -ne 0) { throw "[$Db] local BACKUP failed (rc=$rc)" }

    if (-not (Test-Path $bakLocal)) { throw "[$Db] local file not written: $bakLocal" }
    $sz = [math]::Round((Get-Item $bakLocal).Length / 1MB, 2)
    Write-Log ("[{0}] local file size: {1} MB" -f $Db, $sz)

    $rc = Invoke-Sql "RESTORE VERIFYONLY FROM DISK = N'$bakLocal' WITH CHECKSUM"
    if ($rc -ne 0) { throw "[$Db] local VERIFYONLY failed (rc=$rc)" }
    Write-Log ("[{0}] local VERIFYONLY OK" -f $Db) 'OK'

    # --- Path 2: Azure backup (COPY_ONLY so it doesn't reset the diff base) ---
    Write-Log ("[{0}] azure backup (COPY_ONLY) -> {1}" -f $Db, $bakUrl)
    $sqlAzure = "BACKUP DATABASE [$Db] TO URL = N'$bakUrl' WITH INIT, FORMAT, COPY_ONLY, NAME = N'${Db}-Full-AzureMirror', CHECKSUM"
    $rc = Invoke-Sql $sqlAzure
    if ($rc -ne 0) { throw "[$Db] Azure BACKUP failed (rc=$rc)" }

    $rc = Invoke-Sql "RESTORE VERIFYONLY FROM URL = N'$bakUrl' WITH CHECKSUM"
    if ($rc -ne 0) { throw "[$Db] Azure VERIFYONLY failed (rc=$rc)" }
    Write-Log ("[{0}] azure VERIFYONLY OK" -f $Db) 'OK'
}

function Invoke-ChainAwareRetention {
    param([string]$Db)

    $fulls = Get-ChildItem -Path $FullDir -Filter ("{0}_FULL_*.bak" -f $Db) -ErrorAction SilentlyContinue |
             Sort-Object LastWriteTime -Descending

    if ($fulls.Count -le $RetentionDays) {
        Write-Log ("[{0}] retention: {1} fulls present, keep <= {2}; nothing to delete" -f $Db, $fulls.Count, $RetentionDays)
        return
    }

    $keep   = $fulls | Select-Object -First $RetentionDays
    $delete = $fulls | Select-Object -Skip  $RetentionDays
    $cutoff = ($keep | Select-Object -Last 1).LastWriteTime
    Write-Log ("[{0}] retention: keep {1} fulls, delete {2}; log cutoff = {3}" -f $Db, $keep.Count, $delete.Count, $cutoff)

    foreach ($f in $delete) {
        $age = [int]((Get-Date) - $f.LastWriteTime).TotalDays
        Write-Log ("  rm local full: {0} ({1} days)" -f $f.Name, $age)
        Remove-Item -Path $f.FullName -Force
    }

    Get-ChildItem -Path $LogBackupDir -Filter ("{0}_LOG_*.trn" -f $Db) -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff } |
        ForEach-Object {
            Write-Log ("  rm local log: {0}" -f $_.Name)
            Remove-Item -Path $_.FullName -Force
        }
    # Note: Azure-side retention is handled by an Azure Storage lifecycle policy (set up separately).
}

try {
    Write-Log "=== Aras full-backup run starting ==="

    foreach ($db in $UserDBs)   { Backup-OneDb -Db $db }
    foreach ($db in $SystemDBs) { Backup-OneDb -Db $db }

    foreach ($db in $UserDBs) { Invoke-ChainAwareRetention -Db $db }

    $cutoffSys = (Get-Date).AddDays(-$RetentionDays)
    foreach ($db in $SystemDBs) {
        Get-ChildItem -Path $FullDir -Filter ("{0}_FULL_*.bak" -f $db) -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoffSys } |
            Remove-Item -Force
    }

    Get-ChildItem -Path $LogDir -Filter "backup-full_*.log" -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoffSys } |
        Remove-Item -Force

    Write-Log "=== Aras full-backup run completed successfully ===" 'OK'
    exit 0
}
catch {
    Write-Log ("FATAL: " + $_.Exception.Message) 'ERR'
    Write-Log $_.ScriptStackTrace 'ERR'
    try {
        Write-EventLog -LogName Application -Source $EvtSource -EntryType Error -EventId 5001 `
            -Message ("Aras full backup failed: " + $_.Exception.Message + ". See " + $logFile)
    } catch { }
    exit 1
}

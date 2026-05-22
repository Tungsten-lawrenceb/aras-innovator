# Aras backup -- weekly DBCC CHECKDB integrity verification
# Runs as SYSTEM via Task Scheduler on Sunday at 03:00
# Catches logical corruption that CHECKSUM backup verification does not.

$ErrorActionPreference = 'Stop'

$Instance   = 'localhost\SQLEXPRESS'
$LogDir     = 'C:\Backups\Aras\Logs'
$EvtSource  = 'ArasBackup'
$Databases  = @('InnovatorSolutions','master','msdb')

$runTs   = Get-Date -Format 'yyyyMMdd_HHmmss'
$logFile = Join-Path $LogDir "checkdb_${runTs}.log"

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

$hadFailures = $false
try {
    Write-Log "=== DBCC CHECKDB run starting ==="

    foreach ($db in $Databases) {
        Write-Log ("[{0}] DBCC CHECKDB starting" -f $db)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $sql = "DBCC CHECKDB([$db]) WITH NO_INFOMSGS, ALL_ERRORMSGS, DATA_PURITY"
        $rc = Invoke-Sql $sql
        $sw.Stop()
        if ($rc -ne 0) {
            Write-Log ("[{0}] DBCC CHECKDB FAILED in {1}s (rc={2})" -f $db, [int]$sw.Elapsed.TotalSeconds, $rc) 'ERR'
            $hadFailures = $true
        } else {
            Write-Log ("[{0}] DBCC CHECKDB OK in {1}s" -f $db, [int]$sw.Elapsed.TotalSeconds) 'OK'
        }
    }

    # Retention for checkdb logs
    Get-ChildItem -Path $LogDir -Filter "checkdb_*.log" -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-90) } |
        Remove-Item -Force

    if ($hadFailures) {
        $msg = "DBCC CHECKDB reported corruption in at least one database. See $logFile"
        Write-Log $msg 'ERR'
        try {
            Write-EventLog -LogName Application -Source $EvtSource -EntryType Error -EventId 5003 -Message $msg
        } catch { }
        exit 2
    }

    Write-Log "=== DBCC CHECKDB run completed cleanly ===" 'OK'
    exit 0
}
catch {
    Write-Log ("FATAL: " + $_.Exception.Message) 'ERR'
    Write-Log $_.ScriptStackTrace 'ERR'
    try {
        Write-EventLog -LogName Application -Source $EvtSource -EntryType Error -EventId 5003 `
            -Message ("DBCC CHECKDB script failed: " + $_.Exception.Message + ". See " + $logFile)
    } catch { }
    exit 1
}

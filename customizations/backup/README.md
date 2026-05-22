# Aras backup automation (.104 → local disk + Azure Blob)

Three PowerShell scripts run as SYSTEM via Windows Task Scheduler. They back up
the Aras Innovator SQL Express databases to both `C:\Backups\Aras\` and to
Azure Blob Storage. Local backup is the canonical chain; Azure is the off-box
mirror.

## Scripts

| Script | Schedule | What it does |
|---|---|---|
| `Backup-Aras-Full.ps1` | Daily 01:00 | Full backup of `InnovatorSolutions` + `master` + `msdb`. Local via `BACKUP TO DISK`, Azure via `BACKUP TO URL ... WITH COPY_ONLY`. Both `RESTORE VERIFYONLY`'d. Chain-aware retention (14 days). |
| `Backup-Aras-Log.ps1` | Every 15 min | Transaction log backup of `InnovatorSolutions`. Local via `BACKUP LOG TO DISK`, Azure via PowerShell `Invoke-RestMethod PUT` (a second `BACKUP LOG TO URL` would have nothing to capture after the local one truncates). |
| `Backup-Aras-CheckDb.ps1` | Sundays 03:00 | Weekly `DBCC CHECKDB` with `NO_INFOMSGS, ALL_ERRORMSGS, DATA_PURITY` against all three DBs. Catches logical corruption that CHECKSUM backups don't. |

## Layout on the box

```
C:\Scripts\                             # the three .ps1 above
C:\Scripts\azure-sas.config             # SAS token (ACL: SYSTEM full, Admins read)
C:\Backups\Aras\Full\                   # daily *.bak files
C:\Backups\Aras\Log\                    # *.trn log backup files
C:\Backups\Aras\Logs\                   # script execution logs
```

## Azure side

- Storage account: `arasbackuprc41782`
- Container: `aras-backups`
- SQL Credential name: `https://arasbackuprc41782.blob.core.windows.net/aras-backups`
- SQL Credential identity: `SHARED ACCESS SIGNATURE`, secret = container-scoped SAS (expires 2030-05-22; rotate before then)
- Recommended: Azure Storage Lifecycle Management policy to delete blobs older than 14 days (configure in portal; scripts don't manage Azure-side retention)

## Failures

On failure, scripts write to the Windows Application event log (Source: `ArasBackup`):
- EventId 5001 — full backup failed
- EventId 5002 — log backup failed
- EventId 5003 — DBCC CHECKDB reported issues

```powershell
Get-WinEvent -FilterHashtable @{LogName='Application'; ProviderName='ArasBackup'} -MaxEvents 20
```

## Why this shape

- **SQL Express doesn't support `WITH COMPRESSION` or `MIRROR TO`** (Standard+ features). So we can't mirror locally+Azure in one statement.
- **SQL Agent is disabled on Express**, so scheduling is via Windows Task Scheduler running as SYSTEM (which has sysadmin on the local SQL Express).
- **FULL recovery model + 15-minute log interval** keeps the .ldf bounded (without log backups, it grew to 634 MB in the first 15 days).
- **`COPY_ONLY` on the Azure full backup** keeps Azure copies from interfering with the local differential base / chain semantics.

## Rebuild

Full restore procedure in `/shared/projects/network/reports/RUNBOOK-ARAS-104-REBUILD.md`
(in the network audit working area — not in this repo).

Short version:
1. Reinstall Aras 14.35.0.44037 on a clean SQL Express 2025 host
2. `CREATE CREDENTIAL` pointing at the Azure container with the SAS
3. `RESTORE DATABASE [InnovatorSolutions] FROM URL = ... WITH NORECOVERY` + apply log chain
4. Drop these scripts into `C:\Scripts\`, write the SAS to `C:\Scripts\azure-sas.config` (ACL-restrict), register the three scheduled tasks

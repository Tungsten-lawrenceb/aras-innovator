# Install or update an Aras server-side Method via direct SQL.
#
# Why direct SQL: the Method ItemType uses the "System Item" permission,
# which grants only can_get to World; no identity has API-level can_update
# on it. The Aras UI creates Methods through a privileged execution
# context that the OData/SOAP API doesn't expose. Direct SQL is the same
# pattern used by grant-admin.ps1 and create-mcp-service-user.ps1.
#
# Idempotent: if a Method with the same name already exists, its
# method_code is updated in place (no new generation). If not, a fresh
# row is inserted.
#
# Usage:
#   .\install.ps1 -MethodName MCP_AddMember `
#                 -MethodCodePath C:\Share\customizations\src\aras-mcp-server\aras-methods\MCP_AddMember.cs `
#                 -MethodType "C#" `
#                 -Comments "Adds a User as a Member of a group Identity"
# Optional:
#   -ExecutionAllowedTo <identity-id>    default: Innovator Admin
#   -Server <sqlserver>                  default: localhost\SQLEXPRESS
#   -Database <db>                       default: InnovatorSolutions
#   -DbUser <login>                      default: innovator
#   -DbPassword <pw>                     default: ArasDB-2025!

param(
    [Parameter(Mandatory=$true)][string]$MethodName,
    [Parameter(Mandatory=$true)][string]$MethodCodePath,
    [string]$MethodType    = "C#",
    [string]$Comments      = "",
    [string]$ExecutionAllowedTo = 'DBA5D86402BF43D5976854B8B48FCDD1', # Innovator Admin
    [string]$PermissionId       = 'E902B143591F448F868487447D926B25', # System Item (so OData can see it)
    [string]$CreatorIdentity    = 'DBA5D86402BF43D5976854B8B48FCDD1',
    [string]$Server     = 'localhost\SQLEXPRESS',
    [string]$Database   = 'InnovatorSolutions',
    [string]$DbUser     = 'innovator',
    [string]$DbPassword = 'ArasDB-2025!'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $MethodCodePath)) {
    throw "Method code file not found: $MethodCodePath"
}
$code = Get-Content $MethodCodePath -Raw

$cs = "Server=$Server;Database=$Database;User ID=$DbUser;Password=$DbPassword;TrustServerCertificate=True"
$conn = New-Object System.Data.SqlClient.SqlConnection $cs
$conn.Open()

try {
    # Check for existing row
    $check = $conn.CreateCommand()
    $check.CommandText = "SELECT id FROM innovator.[METHOD] WHERE name = @n AND is_current='1'"
    [void]$check.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n', [System.Data.SqlDbType]::NVarChar, 256)))
    $check.Parameters['@n'].Value = $MethodName
    $existingId = [string]$check.ExecuteScalar()
    $now = [DateTime]::UtcNow

    if ($existingId) {
        Write-Host "Method '$MethodName' exists (id=$existingId); updating method_code in place."
        $upd = $conn.CreateCommand()
        $upd.CommandText = @"
UPDATE innovator.[METHOD]
SET method_code = @code,
    method_type = @mt,
    comments    = @comments,
    execution_allowed_to = @exec,
    permission_id = @perm,
    modified_on = @now,
    modified_by_id = @by
WHERE id = @id AND is_current='1'
"@
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@code', [System.Data.SqlDbType]::NVarChar, -1)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@mt',   [System.Data.SqlDbType]::NVarChar, 32)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@comments',[System.Data.SqlDbType]::NVarChar, -1)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@exec', [System.Data.SqlDbType]::Char, 32)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@perm', [System.Data.SqlDbType]::Char, 32)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now',  [System.Data.SqlDbType]::DateTime)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',   [System.Data.SqlDbType]::Char, 32)))
        [void]$upd.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',   [System.Data.SqlDbType]::Char, 32)))
        $upd.Parameters['@code'].Value     = $code
        $upd.Parameters['@mt'].Value       = $MethodType
        $upd.Parameters['@comments'].Value = if ([string]::IsNullOrEmpty($Comments)) { [DBNull]::Value } else { $Comments }
        $upd.Parameters['@exec'].Value     = $ExecutionAllowedTo
        $upd.Parameters['@perm'].Value     = $PermissionId
        $upd.Parameters['@now'].Value      = $now
        $upd.Parameters['@by'].Value       = $CreatorIdentity
        $upd.Parameters['@id'].Value       = $existingId
        $rows = $upd.ExecuteNonQuery()
        Write-Host "Updated (rows=$rows). method_id = $existingId"
        return
    }

    $methodId = ([guid]::NewGuid().ToString('N')).ToUpper()

    $ins = $conn.CreateCommand()
    $ins.CommandText = @"
INSERT INTO innovator.[METHOD]
    (id, config_id, name, method_type, method_code, comments,
     execution_allowed_to, permission_id,
     created_by_id, created_on, modified_by_id, modified_on,
     is_current, is_released, generation, major_rev, new_version, not_lockable)
VALUES
    (@id, @id, @n, @mt, @code, @comments,
     @exec, @perm,
     @by, @now, @by, @now,
     '1', '1', 1, 'A', '0', '0')
"@
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',   [System.Data.SqlDbType]::Char, 32)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n',    [System.Data.SqlDbType]::NVarChar, 256)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@mt',   [System.Data.SqlDbType]::NVarChar, 32)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@code', [System.Data.SqlDbType]::NVarChar, -1)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@comments',[System.Data.SqlDbType]::NVarChar, -1)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@exec', [System.Data.SqlDbType]::Char, 32)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@perm', [System.Data.SqlDbType]::Char, 32)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',   [System.Data.SqlDbType]::Char, 32)))
    [void]$ins.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now',  [System.Data.SqlDbType]::DateTime)))
    $ins.Parameters['@id'].Value       = $methodId
    $ins.Parameters['@n'].Value        = $MethodName
    $ins.Parameters['@mt'].Value       = $MethodType
    $ins.Parameters['@code'].Value     = $code
    $ins.Parameters['@comments'].Value = if ([string]::IsNullOrEmpty($Comments)) { [DBNull]::Value } else { $Comments }
    $ins.Parameters['@exec'].Value     = $ExecutionAllowedTo
    $ins.Parameters['@perm'].Value     = $PermissionId
    $ins.Parameters['@by'].Value       = $CreatorIdentity
    $ins.Parameters['@now'].Value      = $now

    [void]$ins.ExecuteNonQuery()
    Write-Host "Installed Method '$MethodName' (id=$methodId)"
    Write-Host "Execution allowed to: $ExecutionAllowedTo"
    Write-Host "Note: Aras caches Methods per session/pool. Recycle the"
    Write-Host "'Aras Innovator AppPool ASP.NET Core' app pool to make the"
    Write-Host "new Method callable immediately."
}
finally {
    $conn.Close()
    $conn.Dispose()
}

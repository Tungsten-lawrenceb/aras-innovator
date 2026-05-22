# Wire a server-side Method to an ItemType event via the SERVER_EVENT
# relationship table. Idempotent: skips if the binding already exists.
#
# Why direct SQL: SERVER_EVENT uses the System Item permission family,
# same as Method / Identity. Same workaround pattern.

param(
    [Parameter(Mandatory=$true)][string]$ItemTypeName,
    [Parameter(Mandatory=$true)][string]$MethodName,
    [Parameter(Mandatory=$true)][string]$EventName,
    [int]$SortOrder = 128,
    [string]$Server     = 'localhost\SQLEXPRESS',
    [string]$Database   = 'InnovatorSolutions',
    [string]$DbUser     = 'innovator',
    [string]$DbPassword = 'ArasDB-2025!',
    [string]$CreatorIdentity = 'DBA5D86402BF43D5976854B8B48FCDD1',
    [string]$PermissionId    = 'E902B143591F448F868487447D926B25'
)

$ErrorActionPreference = 'Stop'

$cs = "Server=$Server;Database=$Database;User ID=$DbUser;Password=$DbPassword;TrustServerCertificate=True"
$conn = New-Object System.Data.SqlClient.SqlConnection $cs
$conn.Open()
try {
    # Resolve ItemType id
    $c = $conn.CreateCommand()
    $c.CommandText = "SELECT id FROM innovator.[ITEMTYPE] WHERE name=@n AND is_current='1'"
    [void]$c.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n', [System.Data.SqlDbType]::NVarChar, 256)))
    $c.Parameters['@n'].Value = $ItemTypeName
    $itemTypeId = [string]$c.ExecuteScalar()
    if (-not $itemTypeId) { throw "ItemType not found: $ItemTypeName" }

    # Resolve Method id
    $c2 = $conn.CreateCommand()
    $c2.CommandText = "SELECT id FROM innovator.[METHOD] WHERE name=@n AND is_current='1'"
    [void]$c2.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n', [System.Data.SqlDbType]::NVarChar, 256)))
    $c2.Parameters['@n'].Value = $MethodName
    $methodId = [string]$c2.ExecuteScalar()
    if (-not $methodId) { throw "Method not found: $MethodName" }

    # Check existing binding
    $c3 = $conn.CreateCommand()
    $c3.CommandText = "SELECT id FROM innovator.[SERVER_EVENT] WHERE source_id=@src AND related_id=@rel AND server_event=@ev AND is_current='1'"
    [void]$c3.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@src', [System.Data.SqlDbType]::Char, 32)))
    [void]$c3.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@rel', [System.Data.SqlDbType]::Char, 32)))
    [void]$c3.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@ev',  [System.Data.SqlDbType]::NVarChar, 64)))
    $c3.Parameters['@src'].Value = $itemTypeId
    $c3.Parameters['@rel'].Value = $methodId
    $c3.Parameters['@ev'].Value  = $EventName
    $existing = [string]$c3.ExecuteScalar()
    if ($existing) {
        Write-Host "Binding already exists: $ItemTypeName.$EventName -> $MethodName (id=$existing)"
        return
    }

    $newId = ([guid]::NewGuid().ToString('N')).ToUpper()
    $now = [DateTime]::UtcNow

    $i = $conn.CreateCommand()
    $i.CommandText = @"
INSERT INTO innovator.[SERVER_EVENT]
    (id, config_id, source_id, related_id, server_event, sort_order, permission_id,
     created_by_id, created_on, modified_by_id, modified_on,
     is_current, is_released, generation, major_rev, new_version, not_lockable, is_required)
VALUES
    (@id, @id, @src, @rel, @ev, @ord, @perm,
     @by, @now, @by, @now,
     '1', '1', 1, 'A', '0', '0', '0')
"@
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',   [System.Data.SqlDbType]::Char, 32)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@src',  [System.Data.SqlDbType]::Char, 32)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@rel',  [System.Data.SqlDbType]::Char, 32)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@ev',   [System.Data.SqlDbType]::NVarChar, 64)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@ord',  [System.Data.SqlDbType]::Int)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@perm', [System.Data.SqlDbType]::Char, 32)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',   [System.Data.SqlDbType]::Char, 32)))
    [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now',  [System.Data.SqlDbType]::DateTime)))
    $i.Parameters['@id'].Value = $newId
    $i.Parameters['@src'].Value = $itemTypeId
    $i.Parameters['@rel'].Value = $methodId
    $i.Parameters['@ev'].Value  = $EventName
    $i.Parameters['@ord'].Value = $SortOrder
    $i.Parameters['@perm'].Value = $PermissionId
    $i.Parameters['@by'].Value = $CreatorIdentity
    $i.Parameters['@now'].Value = $now
    [void]$i.ExecuteNonQuery()
    Write-Host "Bound $ItemTypeName.$EventName -> $MethodName (event_id=$newId, sort_order=$SortOrder)"
}
finally {
    $conn.Close()
    $conn.Dispose()
}

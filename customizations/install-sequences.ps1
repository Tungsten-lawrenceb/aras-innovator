# Install or update Aras Sequences for the Tungsten part-numbering scheme.
#
# Pattern: one Sequence per ABB commodity code, named Part_<ABB>.
# Seed values come from the live BoM at
#   /mnt/aras-share/Part_Numbers.md (the spec) and the 810-00001-01 PCBA xlsx
#   (which sets the current high-water mark per ABB).
#
# Idempotent: existing Sequences get their current_value updated to the seed;
# new ones are created.
#
# Why direct SQL: Sequence ItemType uses the "System Item" permission, which
# blocks API writes for non-elevated callers. Same workaround pattern as
# create-mcp-service-user.ps1 and aras-methods/install.ps1.

param(
    [string]$Server     = 'localhost\SQLEXPRESS',
    [string]$Database   = 'InnovatorSolutions',
    [string]$DbUser     = 'innovator',
    [string]$DbPassword = 'ArasDB-2025!',
    [string]$CreatorIdentity = 'DBA5D86402BF43D5976854B8B48FCDD1', # Innovator Admin
    [string]$PermissionId    = 'E902B143591F448F868487447D926B25'  # System Item
)

$ErrorActionPreference = 'Stop'

# (ABB, current_value-seed)
# Seed = next-1, so a call to getNextSequence returns seed+1.
# Codes with existing parts in the 810-00001-01 PCBA BoM get seeded to their max.
$seeds = @(
    # 900 Marketing
    @('900',  0), @('901',  0), @('902',  0), @('910',  0), @('920',  0), @('921',  0),
    # 800 Assembly
    @('810',  1), @('811',  0), @('812',  1), @('813',  0), @('814',  0),
    @('815',  0), @('816',  0), @('817',  0), @('818',  0),
    @('830',  0), @('831',  0), @('840',  0), @('841',  0),
    @('850',  0), @('868',  0),
    # 700 Mechanical
    @('710',  0), @('720',  0), @('730',  0), @('731',  0), @('740',  0),
    @('750',  0), @('760',  0), @('770',  0), @('780',  0),
    @('790',  0), @('791',  0),
    # 300 Component
    @('301',  0),
    @('310',  0), @('311', 21),
    @('320',  2), @('321', 27),
    @('330',  0), @('331', 20),
    @('332',  0), @('333', 27),
    @('340',  5), @('342',  1), @('344',  0), @('348',  2), @('349',  0),
    @('350',  0), @('352',  0), @('354',  0),
    @('360',  0), @('370',  0), @('375',  0),
    @('380',  0), @('382',  0)
)

$cs = "Server=$Server;Database=$Database;User ID=$DbUser;Password=$DbPassword;TrustServerCertificate=True"
$conn = New-Object System.Data.SqlClient.SqlConnection $cs
$conn.Open()

try {
    $created = 0; $updated = 0
    foreach ($pair in $seeds) {
        $abb  = $pair[0]
        $seed = [int]$pair[1]
        $name = "Part_$abb"

        $check = $conn.CreateCommand()
        $check.CommandText = "SELECT id FROM innovator.[SEQUENCE] WHERE name=@n AND is_current='1'"
        [void]$check.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n', [System.Data.SqlDbType]::NVarChar, 256)))
        $check.Parameters['@n'].Value = $name
        $existingId = [string]$check.ExecuteScalar()
        $now = [DateTime]::UtcNow

        if ($existingId) {
            $u = $conn.CreateCommand()
            $u.CommandText = "UPDATE innovator.[SEQUENCE] SET current_value=@v, step=1, modified_on=@now, modified_by_id=@by WHERE id=@id"
            [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@v',   [System.Data.SqlDbType]::Int)))
            [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now', [System.Data.SqlDbType]::DateTime)))
            [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',  [System.Data.SqlDbType]::Char, 32)))
            [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',  [System.Data.SqlDbType]::Char, 32)))
            $u.Parameters['@v'].Value = $seed
            $u.Parameters['@now'].Value = $now
            $u.Parameters['@by'].Value = $CreatorIdentity
            $u.Parameters['@id'].Value = $existingId
            [void]$u.ExecuteNonQuery()
            Write-Host "  updated: $name  current_value=$seed  (id=$existingId)"
            $updated++
        } else {
            $newId = ([guid]::NewGuid().ToString('N')).ToUpper()
            $i = $conn.CreateCommand()
            $i.CommandText = @"
INSERT INTO innovator.[SEQUENCE]
    (id, config_id, name, current_value, step, permission_id,
     created_by_id, created_on, modified_by_id, modified_on,
     is_current, is_released, generation, major_rev, new_version, not_lockable)
VALUES
    (@id, @id, @n, @v, 1, @perm,
     @by, @now, @by, @now,
     '1', '1', 1, 'A', '0', '0')
"@
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',   [System.Data.SqlDbType]::Char, 32)))
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n',    [System.Data.SqlDbType]::NVarChar, 256)))
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@v',    [System.Data.SqlDbType]::Int)))
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@perm', [System.Data.SqlDbType]::Char, 32)))
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',   [System.Data.SqlDbType]::Char, 32)))
            [void]$i.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now',  [System.Data.SqlDbType]::DateTime)))
            $i.Parameters['@id'].Value   = $newId
            $i.Parameters['@n'].Value    = $name
            $i.Parameters['@v'].Value    = $seed
            $i.Parameters['@perm'].Value = $PermissionId
            $i.Parameters['@by'].Value   = $CreatorIdentity
            $i.Parameters['@now'].Value  = $now
            [void]$i.ExecuteNonQuery()
            Write-Host "  created: $name  current_value=$seed  (id=$newId)"
            $created++
        }
    }
    Write-Host ""
    Write-Host "Sequences created: $created  updated: $updated  total: $($created + $updated)"
}
finally {
    $conn.Close()
    $conn.Dispose()
}

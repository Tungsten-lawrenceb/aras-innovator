# Define class_structure trees on Manufacturer Part / Manufacturer / Vendor
# so their `classification` field can be set.
#
# Aras enforces: if class_structure is NULL on an ItemType, no value is a
# valid classification (any PATCH returns "PropertyValue4ClassificationIsInvalid").
# All three of these ItemTypes ship with NULL trees on a vanilla 2025
# install. This script installs lightweight trees:
#
# - Manufacturer Part: same tree as Part (Marketing/Assembly/Mechanical/
#   Component + their ABB leaves). Lets each MP carry the same path as
#   the Part it represents.
# - Manufacturer: 5 industry-level leaves (Electronics, Mechanical, Mixed,
#   Software, Materials).
# - Vendor: 4 service-level leaves (Distributor, Hardware Supplier,
#   Contract Manufacturer, Service Provider).
#
# Idempotent: re-running overwrites class_structure cleanly.

param(
    [string]$Server     = 'localhost\SQLEXPRESS',
    [string]$Database   = 'InnovatorSolutions',
    [string]$DbUser     = 'innovator',
    [string]$DbPassword = 'ArasDB-2025!',
    [string]$CreatorIdentity = 'DBA5D86402BF43D5976854B8B48FCDD1'
)

$ErrorActionPreference = 'Stop'

function NewId { return ([guid]::NewGuid().ToString('N')).ToUpper() }

# Convenience: build a class_structure XML by listing leaves grouped under
# named parents. Returns a single XML string ready to write to the column.
function BuildClassStructure([string]$rootId, [hashtable]$buckets) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendFormat('<class id="{0}">', $rootId)
    foreach ($parent in $buckets.Keys) {
        $children = $buckets[$parent]
        if ($children.Count -eq 0) {
            [void]$sb.AppendFormat('<class name="{0}" id="{1}" />', [System.Security.SecurityElement]::Escape($parent), (NewId))
            continue
        }
        [void]$sb.AppendFormat('<class name="{0}" id="{1}">', [System.Security.SecurityElement]::Escape($parent), (NewId))
        foreach ($leaf in $children) {
            [void]$sb.AppendFormat('<class name="{0}" id="{1}" />', [System.Security.SecurityElement]::Escape($leaf), (NewId))
        }
        [void]$sb.Append('</class>')
    }
    [void]$sb.Append('</class>')
    return $sb.ToString()
}

# --- Manufacturer Part: mirror the Part tree ---------------------------
$mfgPartTaxonomy = @{
    'Marketing' = @(
        '900 - Product Assembly','901 - Assembly Drawing','902 - CLEI Coded Product',
        '910 - Customer Documentation','920 - Sales Collateral','921 - Corporate Collateral'
    )
    'Assembly' = @(
        '810 - Circuit Card Assembly','811 - Assembly Drawing','812 - Bare Board',
        '813 - Fabrication Spec','814 - Fabrication Package','815 - Schematic',
        '816 - Schematic BOM','817 - Layout Design Spec','818 - Mechanical Outline Drawing',
        '830 - Cable Assembly','831 - Cable Documentation','840 - Optical Assembly',
        '841 - Optical Documentation','850 - Mechanical Assembly','868 - License Fee'
    )
    'Mechanical' = @(
        '710 - Sheet Metal','720 - Machined','730 - Plastic Molded','731 - 3D Printed',
        '740 - Extruded','750 - Cast','760 - Fabrication Spec','770 - Electrical Custom',
        '780 - Labels','790 - Mechanical Other','791 - Adhesives and Pads'
    )
    'Component' = @(
        '301 - Consumable Supplies','310 - Resistors TH','311 - Resistors SM',
        '320 - Capacitors TH','321 - Capacitors SM','330 - Semiconductor TH',
        '331 - Semiconductor SM','332 - IC TH','333 - IC SM','340 - Connectors',
        '342 - Electro-Mechanical','344 - Optical Components','348 - Frequency Control',
        '349 - Power Supplies','350 - Magnetics','352 - Fastening Hardware',
        '354 - Hardware','360 - Wire and Cable','370 - Printed Matter','375 - Packaging',
        '380 - Software','382 - Firmware'
    )
}

# --- Manufacturer: industry-level only --------------------------------
$mfrTaxonomy = [ordered]@{
    'Electronics' = @()
    'Mechanical'  = @()
    'Mixed'       = @()
    'Software'    = @()
    'Materials'   = @()
}

# --- Vendor: service-level only ---------------------------------------
$vendorTaxonomy = [ordered]@{
    'Distributor'           = @()
    'Hardware Supplier'     = @()
    'Contract Manufacturer' = @()
    'Service Provider'      = @()
}

$cs = "Server=$Server;Database=$Database;User ID=$DbUser;Password=$DbPassword;TrustServerCertificate=True"
$conn = New-Object System.Data.SqlClient.SqlConnection $cs
$conn.Open()
try {
    function UpdateItemTypeClassStructure([string]$itemTypeName, [string]$xml) {
        $resolve = $conn.CreateCommand()
        $resolve.CommandText = "SELECT id FROM innovator.[ITEMTYPE] WHERE name=@n AND is_current='1'"
        [void]$resolve.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@n', [System.Data.SqlDbType]::NVarChar, 256)))
        $resolve.Parameters['@n'].Value = $itemTypeName
        $itid = [string]$resolve.ExecuteScalar()
        if (-not $itid) { throw "ItemType not found: $itemTypeName" }

        $u = $conn.CreateCommand()
        $u.CommandText = "UPDATE innovator.[ITEMTYPE] SET class_structure=@xml, modified_on=@now, modified_by_id=@by WHERE id=@id AND is_current='1'"
        [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@xml', [System.Data.SqlDbType]::NVarChar, -1)))
        [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now', [System.Data.SqlDbType]::DateTime)))
        [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',  [System.Data.SqlDbType]::Char, 32)))
        [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',  [System.Data.SqlDbType]::Char, 32)))
        $u.Parameters['@xml'].Value = $xml
        $u.Parameters['@now'].Value = [DateTime]::UtcNow
        $u.Parameters['@by'].Value = $CreatorIdentity
        $u.Parameters['@id'].Value = $itid
        $rows = $u.ExecuteNonQuery()
        Write-Host "  ${itemTypeName}: rows=$rows  (root_id=$itid)"
    }

    # Resolve the Part ItemType id to use as root for Manufacturer Part's
    # mirrored tree (we keep the same root id pattern).
    $mp = $conn.CreateCommand()
    $mp.CommandText = "SELECT id FROM innovator.[ITEMTYPE] WHERE name='Manufacturer Part' AND is_current='1'"
    $mpId = [string]$mp.ExecuteScalar()
    $mfg = $conn.CreateCommand()
    $mfg.CommandText = "SELECT id FROM innovator.[ITEMTYPE] WHERE name='Manufacturer' AND is_current='1'"
    $mfgId = [string]$mfg.ExecuteScalar()
    $vc = $conn.CreateCommand()
    $vc.CommandText = "SELECT id FROM innovator.[ITEMTYPE] WHERE name='Vendor' AND is_current='1'"
    $vcId = [string]$vc.ExecuteScalar()

    $mpXml     = BuildClassStructure $mpId  $mfgPartTaxonomy
    $mfgXml    = BuildClassStructure $mfgId $mfrTaxonomy
    $vendorXml = BuildClassStructure $vcId  $vendorTaxonomy

    Write-Host "Updating class_structure on..."
    UpdateItemTypeClassStructure 'Manufacturer Part' $mpXml
    UpdateItemTypeClassStructure 'Manufacturer'      $mfgXml
    UpdateItemTypeClassStructure 'Vendor'            $vendorXml
    Write-Host ""
    Write-Host "Done. Recycle 'Aras Innovator AppPool ASP.NET Core' for the trees to take effect."
}
finally {
    $conn.Close()
    $conn.Dispose()
}

# Replace the Part ItemType class_structure with a Tungsten-extended tree.
#
# Augments the OOB Aras tree (Component, Assembly, Material, Software, Phantom,
# MBOM only Part) with ABB-coded leaves matching the Part_Numbers.md spec:
#   Marketing/   900-921
#   Assembly/    810-868     (under existing Assembly node)
#   Mechanical/  710-790
#   Component/   301-382     (under existing Component node)
#
# The leaf names are "<ABB> - <description>" so the Method can extract the
# ABB by grabbing the first 3 chars of the leaf's path segment.
#
# Idempotent in the same shape: re-running rewrites class_structure cleanly.

param(
    [string]$Server     = 'localhost\SQLEXPRESS',
    [string]$Database   = 'InnovatorSolutions',
    [string]$DbUser     = 'innovator',
    [string]$DbPassword = 'ArasDB-2025!',
    [string]$CreatorIdentity = 'DBA5D86402BF43D5976854B8B48FCDD1'
)

$ErrorActionPreference = 'Stop'

# Existing top-level class IDs (preserve) -- read directly from prior probe.
$existing = @{
    Part      = '4F1AC04A2B484F3ABA4E20DB63808A88'
    Component = '0D83A764A1EA0CB66E34980C4B50F7E7'
    Assembly  = '512FF7893DBCD6D1AC1F55B87A480934'
    Material  = '64801C21172EEEB61692B77CB5E0ABF1'
    Software  = '74DB7ADB15E0E70BD729E8837D0FF3C9'
    Phantom   = 'FE48D56AC36E41E39F75F5F12B145074'
    MBOMOnly  = '7B78B853961840079DCFF719F5A95303'
}

# (parent_top_level, ABB, description)
$taxonomy = @(
    @('Marketing',  '900', 'Product Assembly'),
    @('Marketing',  '901', 'Assembly Drawing'),
    @('Marketing',  '902', 'CLEI Coded Product'),
    @('Marketing',  '910', 'Customer Documentation'),
    @('Marketing',  '920', 'Sales Collateral'),
    @('Marketing',  '921', 'Corporate Collateral'),
    @('Assembly',   '810', 'Circuit Card Assembly'),
    @('Assembly',   '811', 'Assembly Drawing'),
    @('Assembly',   '812', 'Bare Board'),
    @('Assembly',   '813', 'Fabrication Spec'),
    @('Assembly',   '814', 'Fabrication Package'),
    @('Assembly',   '815', 'Schematic'),
    @('Assembly',   '816', 'Schematic BOM'),
    @('Assembly',   '817', 'Layout Design Spec'),
    @('Assembly',   '818', 'Mechanical Outline Drawing'),
    @('Assembly',   '830', 'Cable Assembly'),
    @('Assembly',   '831', 'Cable Documentation'),
    @('Assembly',   '840', 'Optical Assembly'),
    @('Assembly',   '841', 'Optical Documentation'),
    @('Assembly',   '850', 'Mechanical Assembly'),
    @('Assembly',   '868', 'License Fee'),
    @('Mechanical', '710', 'Sheet Metal'),
    @('Mechanical', '720', 'Machined'),
    @('Mechanical', '730', 'Plastic Molded'),
    @('Mechanical', '731', '3D Printed'),
    @('Mechanical', '740', 'Extruded'),
    @('Mechanical', '750', 'Cast'),
    @('Mechanical', '760', 'Fabrication Spec'),
    @('Mechanical', '770', 'Electrical Custom'),
    @('Mechanical', '780', 'Labels'),
    @('Mechanical', '790', 'Mechanical Other'),
    @('Mechanical', '791', 'Adhesives and Pads'),
    @('Component',  '301', 'Consumable Supplies'),
    @('Component',  '310', 'Resistors TH'),
    @('Component',  '311', 'Resistors SM'),
    @('Component',  '320', 'Capacitors TH'),
    @('Component',  '321', 'Capacitors SM'),
    @('Component',  '330', 'Semiconductor TH'),
    @('Component',  '331', 'Semiconductor SM'),
    @('Component',  '332', 'IC TH'),
    @('Component',  '333', 'IC SM'),
    @('Component',  '340', 'Connectors'),
    @('Component',  '342', 'Electro-Mechanical'),
    @('Component',  '344', 'Optical Components'),
    @('Component',  '348', 'Frequency Control'),
    @('Component',  '349', 'Power Supplies'),
    @('Component',  '350', 'Magnetics'),
    @('Component',  '352', 'Fastening Hardware'),
    @('Component',  '354', 'Hardware'),
    @('Component',  '360', 'Wire and Cable'),
    @('Component',  '370', 'Printed Matter'),
    @('Component',  '375', 'Packaging'),
    @('Component',  '380', 'Software'),
    @('Component',  '382', 'Firmware')
)

function NewId { return ([guid]::NewGuid().ToString('N')).ToUpper() }

# Bucket leaves by parent name
$bucketed = @{ 'Marketing'=@(); 'Mechanical'=@(); 'Assembly'=@(); 'Component'=@() }
foreach ($t in $taxonomy) {
    $parent = $t[0]; $abb = $t[1]; $desc = $t[2]
    $leafName = "$abb - $desc"
    $bucketed[$parent] += ,@($leafName, (NewId))
}

# Build the inner-class XML for each top-level container.
function ChildrenXml($parentName) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($pair in $bucketed[$parentName]) {
        $n = [System.Security.SecurityElement]::Escape($pair[0])
        $id = $pair[1]
        [void]$sb.AppendFormat('<class name="{0}" id="{1}" />', $n, $id)
    }
    return $sb.ToString()
}

$marketingId = NewId
$mechanicalId = NewId
$componentChildren = ChildrenXml 'Component'
$assemblyChildren  = ChildrenXml 'Assembly'
$marketingChildren = ChildrenXml 'Marketing'
$mechanicalChildren = ChildrenXml 'Mechanical'

# Compose full class_structure XML. Order: Component, Assembly, Marketing,
# Mechanical (the four "real" parents), then preserve Material/Software/
# Phantom/MBOM only Part as legacy top-level leaves.
$xml = ""
$xml += "<class id=`"$($existing.Part)`">"
$xml += "<class name=`"Component`" id=`"$($existing.Component)`">$componentChildren</class>"
$xml += "<class name=`"Assembly`" id=`"$($existing.Assembly)`">$assemblyChildren</class>"
$xml += "<class name=`"Marketing`" id=`"$marketingId`">$marketingChildren</class>"
$xml += "<class name=`"Mechanical`" id=`"$mechanicalId`">$mechanicalChildren</class>"
$xml += "<class name=`"Material`" id=`"$($existing.Material)`" />"
$xml += "<class name=`"Software`" id=`"$($existing.Software)`" />"
$xml += "<class name=`"Phantom`" id=`"$($existing.Phantom)`" />"
$xml += "<class name=`"MBOM only Part`" id=`"$($existing.MBOMOnly)`" />"
$xml += "</class>"

# Sanity check parseable
try {
    [void][xml]$xml
} catch {
    Write-Error "Generated class_structure is not valid XML: $_"
    return
}

$cs = "Server=$Server;Database=$Database;User ID=$DbUser;Password=$DbPassword;TrustServerCertificate=True"
$conn = New-Object System.Data.SqlClient.SqlConnection $cs
$conn.Open()
try {
    $u = $conn.CreateCommand()
    $u.CommandText = "UPDATE innovator.[ITEMTYPE] SET class_structure=@xml, modified_on=@now, modified_by_id=@by WHERE id=@id AND is_current='1'"
    [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@xml', [System.Data.SqlDbType]::NVarChar, -1)))
    [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@now', [System.Data.SqlDbType]::DateTime)))
    [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@by',  [System.Data.SqlDbType]::Char, 32)))
    [void]$u.Parameters.Add((New-Object System.Data.SqlClient.SqlParameter('@id',  [System.Data.SqlDbType]::Char, 32)))
    $u.Parameters['@xml'].Value = $xml
    $u.Parameters['@now'].Value = [DateTime]::UtcNow
    $u.Parameters['@by'].Value = $CreatorIdentity
    $u.Parameters['@id'].Value = $existing.Part
    $rows = $u.ExecuteNonQuery()
    Write-Host "Updated Part class_structure (rows=$rows)."
    Write-Host "Tree: Component($($bucketed.Component.Count) leaves), Assembly($($bucketed.Assembly.Count)), Marketing($($bucketed.Marketing.Count)), Mechanical($($bucketed.Mechanical.Count)), + Material/Software/Phantom/MBOM only Part (legacy leaves)"
}
finally {
    $conn.Close()
    $conn.Dispose()
}

param(
    [Parameter(Mandatory=$true)][string]$AmlFile,
    [string]$BaseUrl  = "http://localhost/InnovatorServer",
    [string]$Database = "InnovatorSolutions",
    [string]$User     = "admin",
    [string]$PasswordMd5 = "87c2d83626edf109f8552a833f20c389"
)

# 1. Get OAuth bearer token
$tokenResp = Invoke-RestMethod -Uri "$BaseUrl/OAuthServer/connect/token" -Method Post `
    -ContentType "application/x-www-form-urlencoded" `
    -Body "grant_type=password&scope=Innovator&client_id=IOMApp&username=$User&password=$PasswordMd5&database=$Database"
$token = $tokenResp.access_token
if (-not $token) { throw "OAuth token request failed: $tokenResp" }

# 2. POST AML to Server endpoint
$inner = Get-Content $AmlFile -Raw
$soap = @"
<?xml version="1.0" encoding="UTF-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/">
  <SOAP-ENV:Body>
    <ApplyAML>$inner</ApplyAML>
  </SOAP-ENV:Body>
</SOAP-ENV:Envelope>
"@

$headers = @{
    "Authorization" = "Bearer $token"
    "DATABASE"      = $Database
    "SOAPACTION"    = "ApplyAML"
    "Content-Type"  = "text/xml; charset=utf-8"
}

try {
    $resp = Invoke-WebRequest -Uri "$BaseUrl/Server/InnovatorServer.aspx" -Method Post -Body $soap -Headers $headers -UseBasicParsing
    Write-Host "HTTP $($resp.StatusCode)"
    Write-Host $resp.Content
    if ($resp.Content -match "<faultcode>" -or $resp.Content -match "<SOAP-ENV:Fault>" -or $resp.Content -match "isError=`"1`"") {
        Write-Host "FAULT in response."
        exit 2
    }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)"
    if ($_.Exception.Response) {
        $stream = $_.Exception.Response.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream)
        Write-Host $reader.ReadToEnd()
    }
    exit 1
}

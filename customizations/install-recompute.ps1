$base = 'C:\Share\customizations\src\aras-mcp-server\aras-methods'
# Install the Method
& "$base\install.ps1" `
    -MethodName 'MCP_RecomputeMPUnitPrice' `
    -MethodCodePath "$base\MCP_RecomputeMPUnitPrice.cs" `
    -MethodType 'C#' `
    -Comments 'Recompute MP.unit_price = min(Vendor Part.unit_price) on Vendor Part add/update/delete.'
Write-Output '---'
# Bind to events
foreach ($event in 'onAfterAdd', 'onAfterUpdate', 'onAfterDelete') {
    Write-Output "Binding Vendor Part.$event -> MCP_RecomputeMPUnitPrice"
    & "$base\install-event-binding.ps1" `
        -ItemTypeName 'Vendor Part' `
        -MethodName 'MCP_RecomputeMPUnitPrice' `
        -EventName $event
}

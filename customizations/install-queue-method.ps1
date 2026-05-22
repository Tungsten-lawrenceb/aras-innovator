$base = 'C:\Share\customizations\src\aras-mcp-server\aras-methods'
& "$base\install.ps1" `
    -MethodName 'MCP_QueueDatasheetFetch' `
    -MethodCodePath "$base\MCP_QueueDatasheetFetch.cs" `
    -MethodType 'C#' `
    -Comments 'Create a Queued DatasheetFetchRequest for the calling Manufacturer Part. Idempotent on (MP, DigiKey).'

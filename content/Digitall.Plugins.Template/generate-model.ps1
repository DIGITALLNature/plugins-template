if (-not [string]::IsNullOrEmpty($env:DGTP_CONNECTION_STRING)) {
    throw "Unset DGTP_CONNECTION_STRING before using the named connection in this script."
}

Push-Location $PSScriptRoot
try {
    dotnet tool run dgtp -- codegeneration (Join-Path $PSScriptRoot "TemplateProject") --config (Join-Path $PSScriptRoot "model.json") --folder Model --connection '__DGTP_CONNECTION_NAME__'
    if ($LASTEXITCODE -ne 0) { throw "Model generation failed with exit code $LASTEXITCODE." }
}
finally {
    Pop-Location
}

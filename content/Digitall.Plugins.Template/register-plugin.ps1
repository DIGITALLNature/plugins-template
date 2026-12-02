param(
    [Parameter(Mandatory)]
    [string] $PackagePath
)

if (-not [string]::IsNullOrEmpty($env:DGTP_CONNECTION_STRING)) {
    throw "Unset DGTP_CONNECTION_STRING before using the named connection in this script."
}

$package = [System.IO.Path]::GetFullPath($PackagePath, (Get-Location).ProviderPath)

Push-Location $PSScriptRoot
try {
    dotnet tool run dgtp -- plugin push $package --publisher-prefix '__DGTP_PUBLISHER_PREFIX__' --solution '__DGTP_SOLUTION__' --connection '__DGTP_CONNECTION_NAME__' --confirm
    if ($LASTEXITCODE -ne 0) { throw "Plugin registration failed with exit code $LASTEXITCODE." }
}
finally {
    Pop-Location
}

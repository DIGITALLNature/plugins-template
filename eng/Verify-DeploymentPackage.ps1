param(
    [Parameter(Mandatory)]
    [string] $PackagePath,

    [Parameter(Mandatory)]
    [string] $AssemblyName,

    [Parameter(Mandatory)]
    [string] $PublishDirectory
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $PackagePath -PathType Leaf)) {
    throw "Deployment package was not found: $PackagePath"
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $PackagePath))
$temporaryDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString("N"))

try {
    $assemblyEntries = @($archive.Entries | Where-Object { $_.FullName -match '\.dll$' })
    $assemblyNames = @($assemblyEntries | ForEach-Object { [System.IO.Path]::GetFileName($_.FullName) })
    $requiredAssemblies = @(
        "$AssemblyName.dll",
        "Digitall.Plugins.dll",
        "Digitall.Plugins.Registration.dll"
    )
    $missingAssemblies = @($requiredAssemblies | Where-Object { $_ -notin $assemblyNames })
    if ($missingAssemblies.Count -gt 0) {
        throw "Deployment package is missing required runtime assemblies: $($missingAssemblies -join ', ')"
    }

    $platformAssemblies = @(
        "Microsoft.Xrm.Sdk.dll",
        "Microsoft.Crm.Sdk.Proxy.dll",
        "Microsoft.Xrm.Sdk.Data.dll",
        "Microsoft.Xrm.Sdk.Deployment.dll",
        "Microsoft.Xrm.Sdk.Workflow.dll",
        "Microsoft.CrmSdk.CoreAssemblies.dll"
    )
    $includedPlatformAssemblies = @($platformAssemblies | Where-Object { $_ -in $assemblyNames })
    if ($includedPlatformAssemblies.Count -gt 0) {
        throw "Deployment package includes platform-provided SDK assemblies: $($includedPlatformAssemblies -join ', ')"
    }

    if (-not (Test-Path -LiteralPath $PublishDirectory -PathType Container)) {
        throw "Published runtime output was not found: $PublishDirectory"
    }

    $publishedAssemblies = @(Get-ChildItem -LiteralPath $PublishDirectory -Filter "*.dll" -File |
        ForEach-Object { $_.Name } |
        Where-Object { $_ -notin $platformAssemblies })
    $missingRuntimeAssemblies = @($publishedAssemblies | Where-Object { $_ -notin $assemblyNames })
    if ($missingRuntimeAssemblies.Count -gt 0) {
        throw "Deployment package is missing published runtime dependencies: $($missingRuntimeAssemblies -join ', ')"
    }

    $null = New-Item -ItemType Directory -Path $temporaryDirectory
    foreach ($entry in $assemblyEntries) {
        $relativePath = $entry.FullName.Replace("/", [System.IO.Path]::DirectorySeparatorChar)
        $destination = Join-Path $temporaryDirectory $relativePath
        $destinationDirectory = Split-Path -Parent $destination
        $null = New-Item -ItemType Directory -Force -Path $destinationDirectory
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
    }

    $registrationAssemblies = @(Get-ChildItem -LiteralPath $temporaryDirectory -Filter "Digitall.Plugins.Registration.dll" -Recurse -File)
    $publishedRegistration = Join-Path $PublishDirectory "Digitall.Plugins.Registration.dll"
    if ($registrationAssemblies.Count -ne 1 -or
        (Get-FileHash -LiteralPath $registrationAssemblies[0].FullName).Hash -ne (Get-FileHash -LiteralPath $publishedRegistration).Hash) {
        throw "The deployment package does not contain the published registration assembly."
    }

    $pluginAssemblyPath = Get-ChildItem -LiteralPath $temporaryDirectory -Filter "$AssemblyName.dll" -Recurse |
        Select-Object -First 1 -ExpandProperty FullName
    if (-not $pluginAssemblyPath) {
        throw "Could not extract the plugin assembly from the deployment package."
    }

    & pwsh -NoProfile -File (Join-Path $PSScriptRoot "Verify-RegistrationMetadata.ps1") -AssemblyPath $pluginAssemblyPath -DependencyDirectory (Split-Path -Parent $PublishDirectory)
    if ($LASTEXITCODE -ne 0) {
        throw "Registration metadata verification failed for $AssemblyName.dll."
    }

    Write-Host "Verified deployment package: $PackagePath"
    Write-Host "Runtime assemblies: $($publishedAssemblies -join ', ')"
    Write-Host "Registration metadata: Digitall.Plugins.Registration.PluginRegistrationAttribute"
}
finally {
    $archive.Dispose()
    if (Test-Path -LiteralPath $temporaryDirectory) {
        Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force
    }
}

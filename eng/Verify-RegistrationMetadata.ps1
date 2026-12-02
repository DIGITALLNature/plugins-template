param(
    [Parameter(Mandatory)]
    [string] $AssemblyPath,

    [Parameter(Mandatory)]
    [string] $DependencyDirectory
)

$ErrorActionPreference = "Stop"
$assemblyDirectory = Split-Path -Parent $AssemblyPath
$resolveHandler = [System.ResolveEventHandler] {
    param($sender, $eventArgs)

    $dependencyName = "$($eventArgs.Name.Split(',')[0]).dll"
    foreach ($directory in @($assemblyDirectory, $DependencyDirectory)) {
        $dependencyPath = Join-Path $directory $dependencyName
        if (Test-Path -LiteralPath $dependencyPath -PathType Leaf) {
            return [System.Reflection.Assembly]::LoadFrom($dependencyPath)
        }
    }

    return $null
}

[AppDomain]::CurrentDomain.add_AssemblyResolve($resolveHandler)
try {
    foreach ($platformAssembly in @("Microsoft.Xrm.Sdk.dll", "Microsoft.Crm.Sdk.Proxy.dll")) {
        $platformAssemblyPath = Join-Path $DependencyDirectory $platformAssembly
        if (Test-Path -LiteralPath $platformAssemblyPath -PathType Leaf) {
            $null = [System.Reflection.Assembly]::LoadFrom($platformAssemblyPath)
        }
    }

    $pluginAssembly = [System.Reflection.Assembly]::LoadFrom($AssemblyPath)
    $registrationAttribute = $null
    foreach ($type in $pluginAssembly.GetTypes()) {
        foreach ($attribute in $type.GetCustomAttributesData()) {
            if ($attribute.AttributeType.FullName -eq "Digitall.Plugins.Registration.PluginRegistrationAttribute") {
                $registrationAttribute = $attribute
                break
            }
        }
    }

    if ($null -eq $registrationAttribute) {
        throw "No Digitall.Plugins.Registration.PluginRegistrationAttribute was found in $AssemblyPath."
    }

    $arguments = @($registrationAttribute.ConstructorArguments)
    if ($arguments.Count -ne 3 -or
        [int]$arguments[0].Value -ne 0 -or
        $arguments[1].Value -ne "Create" -or
        [int]$arguments[2].Value -ne 20) {
        throw "The plugin registration attribute does not describe the expected synchronous Create/PreOperation step."
    }

    $entityArgument = $registrationAttribute.NamedArguments |
        Where-Object { $_.MemberName -eq "PrimaryEntityName" } |
        Select-Object -First 1
    if ($null -eq $entityArgument -or $entityArgument.TypedValue.Value -ne "account") {
        throw "The plugin registration attribute does not target the expected account entity."
    }
}
finally {
    [AppDomain]::CurrentDomain.remove_AssemblyResolve($resolveHandler)
}

Write-Host "Registration metadata verified: synchronous Create/PreOperation on account."

$ErrorActionPreference = "Stop"

$repositoryRoot = Split-Path -Parent $PSScriptRoot
$verificationRoot = Join-Path $repositoryRoot "artifacts\verification"
$verificationDirectory = Join-Path $verificationRoot (Get-Date -Format "yyyyMMddHHmmssfff")
$packageDirectory = Join-Path $verificationDirectory "template-package"
$generatedDirectory = Join-Path $verificationDirectory "generated"
$templateProject = Join-Path $repositoryRoot "Digitall.Plugins.Template.csproj"
$templateVersion = ([xml](Get-Content -LiteralPath $templateProject -Raw)).Project.PropertyGroup.Version
if (-not $templateVersion) {
    throw "Template package version is missing from $templateProject."
}
$templatePackage = Join-Path $packageDirectory "Digitall.Plugins.Template.$templateVersion.nupkg"
$previousCliHome = $env:DOTNET_CLI_HOME

$null = New-Item -ItemType Directory -Force -Path $packageDirectory, $generatedDirectory
$env:DOTNET_CLI_HOME = Join-Path $verificationDirectory "dotnet-home"
$null = New-Item -ItemType Directory -Path $env:DOTNET_CLI_HOME

Push-Location $repositoryRoot
try {
    dotnet pack $templateProject --configuration Release --output $packageDirectory
    if ($LASTEXITCODE -ne 0) {
        throw "Packing the template failed with exit code $LASTEXITCODE."
    }

    if (-not (Test-Path -LiteralPath $templatePackage -PathType Leaf)) {
        throw "Expected template package was not created: $templatePackage"
    }

    dotnet new install $templatePackage
    if ($LASTEXITCODE -ne 0) {
        throw "Installing the locally packed template failed with exit code $LASTEXITCODE."
    }

    $scenarios = @(
        @{
            Name = "Contoso.Plugins"
            Namespace = "Contoso.Plugins"
            Output = Join-Path $generatedDirectory "default"
            ExplicitNamespace = $false
        },
        @{
            Name = "Fabrikam.Plugins"
            Namespace = "Fabrikam.Dataverse"
            Output = Join-Path $generatedDirectory "explicit"
            ExplicitNamespace = $true
        }
    )

    foreach ($scenario in $scenarios) {
        $arguments = @(
            "new",
            "digitall-plugin",
            "--name", $scenario.Name,
            "--output", $scenario.Output
        )
        if ($scenario.ExplicitNamespace) {
            $arguments += @("--namespace", $scenario.Namespace)
        }

        & dotnet @arguments
        if ($LASTEXITCODE -ne 0) {
            throw "Generating $($scenario.Name) failed with exit code $LASTEXITCODE."
        }

        $projectPath = Join-Path $scenario.Output "$($scenario.Name).csproj"
        $sourcePath = Join-Path $scenario.Output "Plugin.cs"
        if (-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
            throw "Generated project file was not renamed to $projectPath."
        }
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
            throw "Generated plugin source was not found at $sourcePath."
        }
        if (-not (Test-Path -LiteralPath (Join-Path $scenario.Output "global.json") -PathType Leaf)) {
            throw "Generated project does not pin the SDK required by Microsoft.PowerApps.MSBuild.Plugin."
        }

        $projectContent = Get-Content -LiteralPath $projectPath -Raw
        $sourceContent = Get-Content -LiteralPath $sourcePath -Raw
        $readmeContent = Get-Content -LiteralPath (Join-Path $scenario.Output "README.md") -Raw
        $generatedGlobal = Get-Content -LiteralPath (Join-Path $scenario.Output "global.json") -Raw | ConvertFrom-Json
        if ($generatedGlobal.sdk.version -ne "10.0.100" -or $generatedGlobal.sdk.rollForward -ne "latestFeature") {
            throw "Generated global.json does not constrain builds to the .NET 10 feature band."
        }
        if ($projectContent -notmatch "<RootNamespace>$([regex]::Escape($scenario.Namespace))</RootNamespace>") {
            throw "Generated project has an unexpected root namespace for $($scenario.Name)."
        }
        if ($projectContent -notmatch "<PackageId>$([regex]::Escape($scenario.Name))</PackageId>" -or
            $projectContent -notmatch "<AssemblyName>$([regex]::Escape($scenario.Name))</AssemblyName>") {
            throw "Generated project identity was not renamed to $($scenario.Name)."
        }
        if ($sourceContent -notmatch "namespace $([regex]::Escape($scenario.Namespace));") {
            throw "Generated source has an unexpected namespace for $($scenario.Name)."
        }
        if ($sourceContent -match "TemplateNamespace|TemplateProject" -or
            $projectContent -match "TemplateNamespace|TemplateProject" -or
            $readmeContent -notmatch "dotnet new install Digitall\.Plugins\.Template") {
            throw "Generated content contains an unresolved placeholder or changed the template package ID."
        }
        $deploymentCommand = 'dgtp plugin push (Join-Path "bin" (Join-Path "Release" "{0}.1.0.0.nupkg")) --publisher-prefix "<your-publisher-prefix>" --solution "<your-solution-unique-name>"' -f $scenario.Name
        if (-not $readmeContent.Contains($deploymentCommand) -or $readmeContent -match '(?m)^dgtp .*\s--publish(?:\s|$)') {
            throw "Generated README does not contain the supported plugin package deployment command."
        }
        if ($readmeContent -notmatch 'manually register the plugin step') {
            throw "Generated README is missing the manual deployment path."
        }

        Push-Location $scenario.Output
        try {
            $sdkVersion = (dotnet --version).Trim()
            if ($LASTEXITCODE -ne 0 -or $sdkVersion -notmatch "^10\.0\.") {
                throw "Expected the generated project to select .NET SDK 10, but found '$sdkVersion'."
            }

            dotnet build "$($scenario.Name).csproj" --configuration Release
            if ($LASTEXITCODE -ne 0) {
                throw "Release-building $($scenario.Name) failed with exit code $LASTEXITCODE."
            }
        }
        finally {
            Pop-Location
        }

        $lockFile = Get-Content -LiteralPath (Join-Path $scenario.Output "packages.lock.json") -Raw | ConvertFrom-Json
        $registrationPackage = $lockFile.dependencies.'.NETFramework,Version=v4.8'.'Digitall.Plugins.Registration'
        if ($registrationPackage.type -ne "Direct" -or $registrationPackage.resolved -ne "3.0.0") {
            throw "Generated project did not resolve Digitall.Plugins.Registration 3.0.0."
        }

        $deploymentPackage = Join-Path $scenario.Output "bin\Release\$($scenario.Name).1.0.0.nupkg"
        $publishDirectory = Join-Path $scenario.Output "bin\Release\net48\publish"
        & (Join-Path $PSScriptRoot "Verify-DeploymentPackage.ps1") -PackagePath $deploymentPackage -AssemblyName $scenario.Name -PublishDirectory $publishDirectory
    }

    $rootReadme = Get-Content -LiteralPath (Join-Path $repositoryRoot "README.md") -Raw
    if (-not $rootReadme.Contains('Set-Location Contoso.Plugins') -or
        -not $rootReadme.Contains('dotnet build Contoso.Plugins.csproj --configuration Release')) {
        throw "The root README no longer documents the verified project-directory build commands."
    }

    $readmeDirectory = Join-Path ([System.IO.Path]::GetTempPath()) "digitall-template-readme-$([Guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Path $readmeDirectory
    try {
        Push-Location $readmeDirectory
        try {
            dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins
            if ($LASTEXITCODE -ne 0) {
                throw "Generating the root README example failed with exit code $LASTEXITCODE."
            }

            Set-Location Contoso.Plugins
            $sdkVersion = (dotnet --version).Trim()
            if ($LASTEXITCODE -ne 0 -or $sdkVersion -notmatch "^10\.0\.") {
                throw "The root README build selected an unexpected SDK: '$sdkVersion'."
            }
            dotnet build Contoso.Plugins.csproj --configuration Release
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath '.\bin\Release\Contoso.Plugins.1.0.0.nupkg' -PathType Leaf)) {
                throw "The root README build did not create its deployment package."
            }
        }
        finally {
            Pop-Location
        }
    }
    finally {
        Remove-Item -LiteralPath $readmeDirectory -Recurse -Force
    }

    Write-Host "Template package, both namespace modes, release builds, deployment contents, and registration metadata verified."
}
finally {
    Pop-Location
    if ($null -eq $previousCliHome) {
        Remove-Item Env:\DOTNET_CLI_HOME -ErrorAction SilentlyContinue
    }
    else {
        $env:DOTNET_CLI_HOME = $previousCliHome
    }
}

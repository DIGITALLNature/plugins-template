$ErrorActionPreference = "Stop"

function Assert-Arguments {
    param([string[]] $Expected)
    if (($global:TemplateTestArguments | ConvertTo-Json -Compress) -ne ($Expected | ConvertTo-Json -Compress)) {
        throw "Unexpected dgtp arguments: $($global:TemplateTestArguments | ConvertTo-Json -Compress); expected $($Expected | ConvertTo-Json -Compress)."
    }
}

function Test-GeneratedScripts {
    param([string] $Root, [string] $Name, [string] $Package, [string] $Connection, [string] $Solution, [string] $Prefix)

    $previousConnection = $env:DGTP_CONNECTION
    $previousConnectionString = $env:DGTP_CONNECTION_STRING
    $env:DGTP_CONNECTION = "unrelated-active-connection"
    $env:DGTP_CONNECTION_STRING = ""
    $global:TemplateTestExitCode = 0
    function dotnet {
        $global:TemplateTestArguments = @($args)
        $global:TemplateTestDirectory = (Get-Location).ProviderPath
        $global:LASTEXITCODE = $global:TemplateTestExitCode
    }

    try {
        $model = Join-Path $Root "generate-model.ps1"
        $register = Join-Path $Root "register-plugin.ps1"
        $start = (Get-Location).ProviderPath
        & $model
        Assert-Arguments @("tool", "run", "dgtp", "codegeneration", (Join-Path $Root $Name),
            "--config", (Join-Path $Root "model.json"), "--folder", "Model", "--connection", $Connection)
        if ($global:TemplateTestDirectory -ne $Root -or (Get-Location).ProviderPath -ne $start) {
            throw "Model script did not use and restore the working directory."
        }
        $relativePackage = [System.IO.Path]::GetRelativePath($start, $Package)
        & $register -PackagePath $relativePackage
        Assert-Arguments @("tool", "run", "dgtp", "plugin", "push", $Package,
            "--publisher-prefix", $Prefix, "--solution", $Solution, "--connection", $Connection, "--confirm")
        if ($global:TemplateTestDirectory -ne $Root -or (Get-Location).ProviderPath -ne $start) {
            throw "Registration script did not use and restore the working directory."
        }
        $global:TemplateTestExitCode = 17
        foreach ($script in @($model, $register)) {
            $failed = $false
            try {
                if ($script -eq $model) { & $script } else { & $script -PackagePath $Package }
            }
            catch { $failed = $_.Exception.Message -match "17" }
            if (-not $failed -or (Get-Location).ProviderPath -ne $start) {
                throw "Script did not propagate failure and restore the working directory: $script"
            }
        }
        foreach ($connectionString in @("test-secret-value", " ")) {
            $env:DGTP_CONNECTION_STRING = $connectionString
            foreach ($script in @($model, $register)) {
                $global:TemplateTestArguments = @()
                $message = ""
                try {
                    if ($script -eq $model) { & $script } else { & $script -PackagePath $Package }
                }
                catch { $message = $_.Exception.Message }
                if (-not $message.Contains("Unset DGTP_CONNECTION_STRING") -or
                    ($connectionString -ne " " -and $message.Contains($connectionString)) -or
                    $global:TemplateTestArguments.Count -ne 0 -or (Get-Location).ProviderPath -ne $start) {
                    throw "Script did not safely reject DGTP_CONNECTION_STRING: $script"
                }
            }
        }
        if ($env:DGTP_CONNECTION -ne "unrelated-active-connection") { throw "Script changed the active connection." }
    }
    finally {
        $env:DGTP_CONNECTION = $previousConnection
        $env:DGTP_CONNECTION_STRING = $previousConnectionString
        Remove-Variable -Name TemplateTestArguments, TemplateTestExitCode, TemplateTestDirectory -Scope Global -ErrorAction SilentlyContinue
    }
}

function Test-Settings {
    param([string] $Root, [hashtable] $Expected, [string[]] $Unsupported)
    $model = Get-Content -LiteralPath (Join-Path $Root "generate-model.ps1") -Raw
    $register = Get-Content -LiteralPath (Join-Path $Root "register-plugin.ps1") -Raw
    $pipeline = Get-Content -LiteralPath (Join-Path $Root "azure-pipelines.yml") -Raw
    foreach ($pair in @(
        @($model, "--connection '$($Expected.Connection)'"),
        @($register, "--connection '$($Expected.Connection)'"),
        @($register, "--solution '$($Expected.Solution)'"),
        @($register, "--publisher-prefix '$($Expected.Prefix)'"),
        @($pipeline, "publisherPrefix: '$($Expected.Prefix)'"),
        @($pipeline, "solutionUniqueName: '$($Expected.Solution)'")
    )) {
        if (-not $pair[0].Contains($pair[1])) { throw "Generated setting missing: $($pair[1])" }
    }
    foreach ($file in Get-ChildItem -LiteralPath $Root -Recurse -Force -File) {
        $content = Get-Content -LiteralPath $file.FullName -Raw
        foreach ($marker in [regex]::Matches($content, '__DGTP_(CONNECTION_NAME|SOLUTION|PUBLISHER_PREFIX)__')) {
            if ($marker.Value -notin @($Expected.Connection, $Expected.Solution, $Expected.Prefix)) {
                throw "Unreplaced setting marker in $($file.FullName)."
            }
        }
        foreach ($value in $Unsupported) {
            if ($value.Length -gt 3 -and $content.Contains($value)) {
                throw "Unsupported value was emitted in $($file.FullName)."
            }
        }
    }
}

function Test-PipelineInputs {
    param([string] $Root, [string] $Name, [string] $Package, [string] $Pipeline, [string] $Staged)
    foreach ($text in @(
        "trigger: none", "pr: none", "refs/heads/main", "CopyFiles@2", "PublishPipelineArtifact@1",
        "PublishTestResults@2", "--report-trx", "download: current", "dotnet tool restore",
        "dotnet tool run dgtp -- plugin push", "--non-interactive", "DGTP_NON_INTERACTIVE", "DGTP_CONNECTION_STRING",
        "$Name/bin/`$(BuildConfiguration)/*.nupkg", "$Name.slnx",
        "$Name.Tests/bin/`$(BuildConfiguration)/net10.0/$Name.Tests.dll",
        "global.json", ".config/dotnet-tools.json",
        "<configure-azure-environment>", "<configure-power-platform-service-connection>"
    )) {
        if (-not $Pipeline.Contains($text)) { throw "Pipeline missing: $text" }
    }
    if (([regex]::Matches($Pipeline, 'useGlobalJson: true')).Count -ne 2 -or
        $Pipeline.IndexOf('download: current') -gt $Pipeline.LastIndexOf('useGlobalJson: true') -or
        $Pipeline.LastIndexOf('useGlobalJson: true') -gt $Pipeline.IndexOf('dotnet tool restore') -or
        $Pipeline -match 'register-plugin\.ps1|Validate deployment artifact|Validate plugin package') {
        throw "Pipeline SDK order or deployment steps are incorrect."
    }
    # Check the files addressed by CopyFiles; hosted Azure task execution is not simulated.
    $packageDirectory = Join-Path $Staged "$Name/bin/Release"
    $null = New-Item -ItemType Directory -Force -Path $packageDirectory, (Join-Path $Staged ".config")
    Copy-Item -LiteralPath (Join-Path $Root "global.json") -Destination $Staged
    Copy-Item -LiteralPath (Join-Path $Root ".config/dotnet-tools.json") -Destination (Join-Path $Staged ".config")
    Copy-Item -LiteralPath $Package -Destination $packageDirectory
    foreach ($path in @("global.json", ".config/dotnet-tools.json", "$Name/bin/Release/$(Split-Path -Leaf $Package)")) {
        if ((Get-FileHash (Join-Path $Root $path)).Hash -ne (Get-FileHash (Join-Path $Staged $path)).Hash) {
            throw "Artifact input differs: $path"
        }
    }
}

$repositoryRoot = Split-Path -Parent $PSScriptRoot
$verificationDirectory = Join-Path $repositoryRoot "artifacts/verification/$(Get-Date -Format 'yyyyMMddHHmmssfff')"
$packageDirectory = Join-Path $verificationDirectory "template-package"
$generatedDirectory = Join-Path $verificationDirectory "generated"
$templateProject = Join-Path $repositoryRoot "Digitall.Plugins.Template.csproj"
$templateVersion = ([xml](Get-Content -LiteralPath $templateProject -Raw)).Project.PropertyGroup.Version
$templatePackage = Join-Path $packageDirectory "Digitall.Plugins.Template.$templateVersion.nupkg"
$previousCliHome = $env:DOTNET_CLI_HOME
$null = New-Item -ItemType Directory -Force -Path $packageDirectory, $generatedDirectory
$env:DOTNET_CLI_HOME = Join-Path $verificationDirectory "dotnet-home"
$null = New-Item -ItemType Directory -Path $env:DOTNET_CLI_HOME

Push-Location $repositoryRoot
try {
    dotnet pack $templateProject --configuration Release --output $packageDirectory
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $templatePackage -PathType Leaf)) { throw "Packing the template failed." }
    dotnet new install $templatePackage
    if ($LASTEXITCODE -ne 0) { throw "Installing the template failed." }

    $cases = @(
        @{ Id = "default"; Name = "Contoso.Plugins"; Namespace = "Contoso.Plugins"; Args = @(); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" }; Build = $true },
        @{ Id = "explicit"; Name = "Fabrikam.Plugins"; Namespace = "Fabrikam.Dataverse"; Args = @("--namespace", "Fabrikam.Dataverse", "--dgtp-connection", "Fabrikam Dev-1.0", "--solution", "Fabrikam_Solution.1", "--publisher-prefix", "fab-1"); Expected = @{ Connection = "Fabrikam Dev-1.0"; Solution = "Fabrikam_Solution.1"; Prefix = "fab-1" }; Build = $true },
        @{ Id = "hyphen"; Name = "my-plugins"; Namespace = "my_plugins"; Args = @("--dgtp-connection", "Local Dev", "--solution", "my_solution", "--publisher-prefix", "pub"); Expected = @{ Connection = "Local Dev"; Solution = "my_solution"; Prefix = "pub" }; Build = $true },
        @{ Id = "mixed"; Name = "Mixed.Plugins"; Namespace = "Mixed.Plugins"; Args = @("--dgtp-connection", " Named Connection ", "--solution", "", "--publisher-prefix", "abc"); Expected = @{ Connection = " Named Connection "; Solution = "REPLACE_ME"; Prefix = "abc" } },
        @{ Id = "quotes"; Name = "Quote.Plugins"; Namespace = "Quote.Plugins"; Args = @("--dgtp-connection", "bad'connection", "--solution", 'bad"solution', "--publisher-prefix", "bad'prefix"); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" }; Unsupported = @("bad'connection", 'bad"solution', "bad'prefix") },
        @{ Id = "newlines"; Name = "Newline.Plugins"; Namespace = "Newline.Plugins"; Args = @("--dgtp-connection", "UNSAFE_CONNECTION`n", "--solution", "UNSAFE_SOLUTION`r`n", "--publisher-prefix", "UNSAFE_PREFIX`n"); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" }; Unsupported = @("UNSAFE_CONNECTION`n", "UNSAFE_SOLUTION`r`n", "UNSAFE_PREFIX`n") },
        @{ Id = "yaml"; Name = "Yaml.Plugins"; Namespace = "Yaml.Plugins"; Args = @("--dgtp-connection", 'bad: # connection', "--solution", '$(bad-solution)', "--publisher-prefix", 'bad:prefix'); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" }; Unsupported = @('bad: # connection', '$(bad-solution)', 'bad:prefix') },
        @{ Id = "empty"; Name = "Empty.Plugins"; Namespace = "Empty.Plugins"; Args = @("--dgtp-connection", "", "--solution", "", "--publisher-prefix", ""); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" } },
        @{ Id = "spaces"; Name = "Spaces.Plugins"; Namespace = "Spaces.Plugins"; Args = @("--dgtp-connection", "   ", "--solution", "solution name", "--publisher-prefix", "prefix name"); Expected = @{ Connection = "REPLACE_ME"; Solution = "REPLACE_ME"; Prefix = "REPLACE_ME" }; Unsupported = @("solution name", "prefix name") },
        @{ Id = "markers"; Name = "Markers.Plugins"; Namespace = "Markers.Plugins"; Args = @("--dgtp-connection", "__DGTP_SOLUTION__", "--solution", "__DGTP_PUBLISHER_PREFIX__", "--publisher-prefix", "__DGTP_CONNECTION_NAME__"); Expected = @{ Connection = "__DGTP_SOLUTION__"; Solution = "__DGTP_PUBLISHER_PREFIX__"; Prefix = "__DGTP_CONNECTION_NAME__" } }
    )
    foreach ($case in $cases) {
        $root = Join-Path $generatedDirectory $case.Id
        $name = $case.Name
        $arguments = @("new", "digitall-plugin", "--name", $name, "--output", $root) + $case.Args
        & dotnet @arguments
        if ($LASTEXITCODE -ne 0) { throw "Generating $($case.Id) failed." }
        Test-Settings -Root $root -Expected $case.Expected -Unsupported @($case.Unsupported)
        if (-not $case.Build) { continue }

        $projectPath = Join-Path $root "$name/$name.csproj"
        $testProjectPath = Join-Path $root "$name.Tests/$name.Tests.csproj"
        $solutionPath = Join-Path $root "$name.slnx"
        foreach ($path in @($projectPath, $testProjectPath, $solutionPath, (Join-Path $root "global.json"), (Join-Path $root ".config/dotnet-tools.json"), (Join-Path $root "register-plugin.ps1"), (Join-Path $root "generate-model.ps1"))) {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Generated file missing: $path" }
        }
        if (Test-Path -LiteralPath (Join-Path $root "scripts")) { throw "Obsolete scripts directory was generated." }
        $solution = [xml](Get-Content -LiteralPath $solutionPath -Raw)
        $solutionProjects = @($solution.Solution.Project | ForEach-Object { $_.Path.Replace('\', '/') })
        if ($solutionProjects.Count -ne 2 -or "$name/$name.csproj" -notin $solutionProjects -or "$name.Tests/$name.Tests.csproj" -notin $solutionProjects) { throw "Solution references incorrect." }
        $testProject = [xml](Get-Content -LiteralPath $testProjectPath -Raw)
        $reference = @($testProject.Project.ItemGroup.ProjectReference | Where-Object { $_ })[0].Include.Replace('\', '/')
        if ($reference -ne "../$name/$name.csproj") { throw "Test project reference incorrect." }
        $project = Get-Content -LiteralPath $projectPath -Raw
        $source = Get-Content -LiteralPath (Join-Path $root "$name/Plugin.cs") -Raw
        $testSource = Get-Content -LiteralPath (Join-Path $root "$name.Tests/PluginTests.cs") -Raw
        if ($project -notmatch "<RootNamespace>$([regex]::Escape($case.Namespace))</RootNamespace>" -or
            $project -notmatch "<PackageId>$([regex]::Escape($name))</PackageId>" -or
            $source -notmatch "namespace $([regex]::Escape($case.Namespace));" -or
            $testSource -notmatch "namespace $([regex]::Escape($case.Namespace)).Tests;") { throw "Project identity or namespace incorrect." }
        $model = Get-Content -LiteralPath (Join-Path $root "model.json") -Raw | ConvertFrom-Json
        $tool = Get-Content -LiteralPath (Join-Path $root ".config/dotnet-tools.json") -Raw | ConvertFrom-Json
        $global = Get-Content -LiteralPath (Join-Path $root "global.json") -Raw | ConvertFrom-Json
        if ($model.version -ne 2 -or $model.type -ne "dotnet" -or $model.output.target -ne "Framework" -or
            $model.namespace -ne "$($case.Namespace).Model" -or $model.entities.names -notcontains "account" -or
            $tool.tools.'dgt.power'.version -ne "3.0.0-beta.24" -or
            $global.sdk.version -ne "10.0.100" -or $global.sdk.rollForward -ne "latestFeature") { throw "Model, tool or SDK pin incorrect." }
        $pipeline = Get-Content -LiteralPath (Join-Path $root "azure-pipelines.yml") -Raw
        $readme = Get-Content -LiteralPath (Join-Path $root "README.md") -Raw
        foreach ($text in @("register-plugin.ps1", "generate-model.ps1", "commands/connection.md", "publisherPrefix",
                "solutionUniqueName", "PowerPlatformSPN", "<configure-azure-environment>", "--confirm", "REPLACE_ME")) {
            if (-not $readme.Contains($text)) { throw "Generated README is missing $text." }
        }
        Push-Location $root
        try {
            $sdk = (dotnet --version).Trim()
            if ($LASTEXITCODE -ne 0 -or $sdk -notmatch '^10\.0\.') { throw "Unexpected SDK: $sdk" }
            dotnet build "$name.slnx" --configuration Release
            if ($LASTEXITCODE -ne 0) { throw "Solution build failed." }
            $testDll = Join-Path $root "$name.Tests/bin/Release/net10.0/$name.Tests.dll"
            $testResults = Join-Path $verificationDirectory "results-$name"
            dotnet exec $testDll --report-trx --results-directory $testResults
            if ($LASTEXITCODE -ne 0) { throw "Starter test failed." }
            $trx = @(Get-ChildItem -LiteralPath $testResults -Filter "*.trx" -File)
            if ($trx.Count -ne 1) { throw "Starter test did not produce exactly one TRX report." }
            $counters = ([xml](Get-Content -LiteralPath $trx[0].FullName -Raw)).TestRun.ResultSummary.Counters
            if ([int]$counters.passed -lt 1 -or [int]$counters.failed -ne 0) { throw "Starter test results incorrect." }
        }
        finally { Pop-Location }
        $lock = Get-Content -LiteralPath (Join-Path $root "$name/packages.lock.json") -Raw | ConvertFrom-Json
        if ($lock.dependencies.'.NETFramework,Version=v4.8'.'Digitall.Plugins.Registration'.resolved -ne "3.0.0") { throw "Incorrect registration dependency." }
        $package = Join-Path $root "$name/bin/Release/$name.1.0.0.nupkg"
        $publish = Join-Path $root "$name/bin/Release/net48/publish"
        & (Join-Path $PSScriptRoot "Verify-DeploymentPackage.ps1") -PackagePath $package -AssemblyName $name -PublishDirectory $publish
        Test-GeneratedScripts -Root $root -Name $name -Package $package -Connection $case.Expected.Connection -Solution $case.Expected.Solution -Prefix $case.Expected.Prefix
        Test-PipelineInputs -Root $root -Name $name -Package $package -Pipeline $pipeline -Staged (Join-Path $verificationDirectory "staged-$name")
    }
    $readme = Get-Content -LiteralPath (Join-Path $repositoryRoot "README.md") -Raw
    if (-not $readme.Contains('Set-Location Contoso.Plugins') -or -not $readme.Contains('dotnet build Contoso.Plugins.slnx --configuration Release') -or
        $readme.IndexOf('.NET 10 SDK') -lt 0 -or $readme.IndexOf('.NET 10 SDK') -gt $readme.IndexOf('dotnet new install')) { throw "Root README SDK workflow incorrect." }
    $outside = Join-Path ([System.IO.Path]::GetTempPath()) "digitall-template-readme-$([Guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Path $outside
    try {
        Push-Location $outside
        try {
            dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins
            if ($LASTEXITCODE -ne 0) { throw "README generation failed." }
            Set-Location Contoso.Plugins
            if ((dotnet --version).Trim() -notmatch '^10\.0\.') { throw "README selected the wrong SDK." }
            dotnet build Contoso.Plugins.slnx --configuration Release
            if ($LASTEXITCODE -ne 0) { throw "README build failed." }
            dotnet exec (Join-Path "Contoso.Plugins.Tests" "bin/Release/net10.0/Contoso.Plugins.Tests.dll")
            if ($LASTEXITCODE -ne 0) { throw "README test failed." }
        }
        finally { Pop-Location }
    }
    finally { Remove-Item -LiteralPath $outside -Recurse -Force }
    Write-Host "Packed template defaults, namespaces, builds, tests, packages, scripts and artifact inputs verified."
}
finally {
    Pop-Location
    $env:DOTNET_CLI_HOME = $previousCliHome
}

# TemplateProject

This solution starts a Dataverse plugin package with an example account plugin and test.
Replace the example before deploying it.

## Build and test locally

Install the .NET 10 SDK (10.0.100 or a later 10.0 feature band) and PowerShell 7.
NuGet.org access is needed for the initial restore. From this solution directory, where
`global.json` selects .NET 10 even if newer SDKs are installed, run:

```powershell
dotnet build TemplateProject.slnx --configuration Release
dotnet exec (Join-Path "TemplateProject.Tests" "bin/Release/net10.0/TemplateProject.Tests.dll")
```

The plugin targets .NET Framework 4.8; the .NET 10 test project executes that plugin
with a simulated Dataverse context. No dgtp, PAC, model generation, or Dataverse
credentials are needed for generation, building, or testing. These local operations
do not change Dataverse.

The build produces `TemplateProject/bin/Release/TemplateProject.1.0.0.nupkg`, including
the plugin and its runtime dependencies. Deploy the package rather than the DLL alone.
If you change the project version, use the resulting package's actual name.

## Customize

Replace the tracing example in `TemplateProject/Plugin.cs` and update its
`PluginRegistration` attribute: the starter handles account `Create` synchronously
in `PreOperation`. Choose the message, entity, stage, mode, filters, execution order,
and images appropriate for your plugin. Update the example test in
`TemplateProject.Tests/PluginTests.cs` to exercise your behavior. See the
[registration reference](https://github.com/DIGITALLNature/DigitallRegistrationPower).

## Optional: generate models

Edit `model.json` to select entities using `entities.names`, `fromSolutions`, or
`mask`, and adjust the namespace as needed. The starter selects `account` and uses
Framework output for the plugin. Install the pinned local dgtp tool, create a named
Dataverse connection using the [connection reference](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/reference/commands/connection.md),
and explicitly run:

```powershell
dotnet tool restore
& (Join-Path "." "generate-model.ps1")
```

This reads metadata from Dataverse and writes generated files under
`TemplateProject/Model/DotNet`. Regeneration replaces generated files in that output
area; keep custom code elsewhere. The pinned dgtp version is a prerelease. See the
[code generation reference](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/reference/commands/codegeneration.md)
for configuration and connection details.

## Optional: add to an existing solution

The generated solution already contains both projects. To also add the plugin to a
different existing solution, run from the directory containing that solution:

```powershell
dotnet sln "<existing-solution.slnx>" add (Join-Path "TemplateProject" "TemplateProject/TemplateProject.csproj")
```

Adjust the path to the generated directory. This only changes the local solution.

## Explicit deployment

Deployment can change Dataverse. Review the package, registration, destination,
publisher prefix, and solution first. Restore the local tool and configure a named
dgtp connection with suitable permissions (see the
[connection reference](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/reference/commands/connection.md)).
From the solution directory, explicitly register:

```powershell
dotnet tool restore
& (Join-Path "." "register-plugin.ps1") -PackagePath (Join-Path "TemplateProject" "bin/Release/TemplateProject.1.0.0.nupkg")
```

The registration script passes `--confirm` to prompt in interactive sessions;
dgtp suppresses that prompt in non-interactive or CI execution. These scripts are
for interactive local use and do not select or change the active connection. If
`DGTP_CONNECTION_STRING` is set and nonempty, unset it before running either script
so the named connection is used. Keep credentials out of files and logs. See the
[plugin command reference](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/reference/commands/plugin.md)
for deployment and solution-membership behavior.

## Generated settings

When creating this solution, optional `--dgtp-connection`, `--solution`, and
`--publisher-prefix` values set defaults in the root scripts. Solution and publisher
also set `solutionUniqueName` and `publisherPrefix` in `azure-pipelines.yml`.
All three accept ASCII letters, digits, dot, underscore, and hyphen. Connection
names may also contain ordinary spaces, but cannot consist only of spaces.
Omitted, empty, or unsupported values are replaced entirely with `REPLACE_ME`.
Review and replace placeholders in both scripts and the pipeline before use. Edit
the commands in the scripts to change their settings. Generation does not store
credentials or connect to Dataverse.

## Azure Pipelines

`azure-pipelines.yml` has automatic CI and PR triggers disabled. Before use:

1. Replace `<configure-azure-environment>` in `environment` and set its approvals and permissions.
2. Replace `<configure-power-platform-service-connection>` in `PowerPlatformSPN` with a
   client-secret Power Platform service connection, and install the Power Platform Build Tools extension.
3. Review `publisherPrefix` and `solutionUniqueName` in the pipeline YAML and replace
   `REPLACE_ME` if necessary.

**A manual run on `main` attempts registration after a successful build and test.**
The registration uses a one-off connection string from the service connection. Review
the [dgtp CI authentication guide](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/guides/ci-cd.md)
for other authentication methods. Enable triggers deliberately only after reviewing
deployment permissions and approvals.

## Create another solution

Install or update the template with `dotnet new install Digitall.Plugins.Template`,
then run `dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins`.
The namespace defaults to a C#-safe version of the name; pass `--namespace Contoso.Dataverse` to choose another.

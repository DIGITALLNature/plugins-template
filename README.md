# DIGITALL Dataverse Plugin Template

This repository contains the native .NET template package **Digitall.Plugins.Template** with identity **Digitall.Plugins.Template** and short name **`digitall-plugin`**. It generates an SDK-style `net48` Dataverse plugin project and a deployment `.nupkg`; it does not require the dgtp initialization wrapper or PAC CLI.

## Use the template

After the package is published to NuGet.org, install it and generate a project with the default namespace (the project name):

```powershell
dotnet new install Digitall.Plugins.Template
dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins
```

Set a distinct namespace with `--namespace`:

```powershell
dotnet new digitall-plugin --name Contoso.Plugins --namespace Contoso.Dataverse --output Contoso.Plugins
```

Change into the generated project directory before building so its `global.json` selects the .NET 10 SDK:

```powershell
Set-Location Contoso.Plugins
dotnet build Contoso.Plugins.csproj --configuration Release
```

See the generated `README.md` for customization, prerequisites, package location, optional solution membership, and explicit deployment guidance. A local build does not deploy to Dataverse.

To update the installed template to the latest stable version, run `dotnet new install Digitall.Plugins.Template` again. To remove it, run `dotnet new uninstall Digitall.Plugins.Template`.

## Develop and verify

Run the end-to-end template check from the repository root in PowerShell:

```powershell
& (Join-Path "eng" "Verify-Template.ps1")
```

The check packs the template, installs the local package with native `dotnet new`, generates both default-namespace and explicit-namespace projects, release-builds each consumer, and inspects the deployment package and registration metadata. It also exercises the documented build from outside the repository. Generated test output is written under `artifacts\verification\`.

The `Build and verify template` workflow runs this check on Windows, Linux, and macOS for pushes and pull requests. Release requires all three checks to pass. The release workflow follows DIGITALL's semantic-release/NuGet convention; publishing requires the repository's authorized `NUGET_TOKEN` and `CI_GITHUB_TOKEN` secrets and release permissions.

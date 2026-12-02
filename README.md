# DIGITALL Dataverse Plugin Template

This repository contains the native .NET template package **Digitall.Plugins.Template** with identity **Digitall.Plugins.Template** and short name **`digitall-plugin`**. It generates a solution with a `net48` Dataverse plugin, a runnable test, and optional tooling for models and deployment. Generation and local builds do not require dgtp or PAC.

## Use the template

Install the .NET 10 SDK (10.0.100 or a later 10.0 feature band) and PowerShell 7
before installing the template. NuGet.org access is needed for package restores.

After the package is published to NuGet.org, install it and generate a project with the default namespace (a C#-safe form of the project name):

```powershell
dotnet new install Digitall.Plugins.Template
dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins
```

Set a distinct namespace with `--namespace`:

```powershell
dotnet new digitall-plugin --name Contoso.Plugins --namespace Contoso.Dataverse --output Contoso.Plugins
```

Optionally supply `--dgtp-connection "Contoso Dev" --solution contoso_solution
--publisher-prefix contoso` to set local script and pipeline defaults. Values allow
ASCII letters, digits, dot, underscore and hyphen; connection names may also contain
spaces and must include a non-space character. Omitted, empty or unsupported values
become `REPLACE_ME`; review the generated scripts and pipeline before use. These
settings are names, not credentials, and generation does not connect to Dataverse.

Change into the generated project directory before building so its `global.json` selects the .NET 10 SDK:

```powershell
Set-Location Contoso.Plugins
dotnet build Contoso.Plugins.slnx --configuration Release
dotnet exec (Join-Path "Contoso.Plugins.Tests" "bin/Release/net10.0/Contoso.Plugins.Tests.dll")
```

See the generated `README.md` for customization, prerequisites, package location, optional solution membership, and explicit deployment guidance. A local build does not deploy to Dataverse.

To update the installed template to the latest stable version, run `dotnet new install Digitall.Plugins.Template` again. To remove it, run `dotnet new uninstall Digitall.Plugins.Template`.

See [CONTRIBUTING.md](CONTRIBUTING.md) for template development and verification.

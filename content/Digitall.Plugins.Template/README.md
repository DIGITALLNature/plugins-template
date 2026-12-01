# TemplateProject

A starter for a Dataverse plugin package using `Digitall.Plugins`. Replace the example plugin and
registration with your own before deploying.

## Requirements

- .NET 10 SDK (10.0.100 or a later 10.0 feature band).
- Access to NuGet.org for the initial restore.

Build from the project directory so `global.json` selects .NET 10, even if a newer SDK is installed.
The project targets .NET Framework 4.8; PAC CLI, dgtp, and Dataverse credentials are not needed to
build it.

## Build

From the project directory, run:

```powershell
dotnet build TemplateProject.csproj --configuration Release
```

The local build creates `bin/Release/TemplateProject.1.0.0.nupkg`, including the plugin and its
runtime dependencies. It does not connect to or change Dataverse. Upload the `.nupkg`, not just the
DLL, to include those dependencies.

## Configure your plugin

In `Plugin.cs`, replace the example tracing logic in `ExecuteInternal` with your own logic. The
example handles an account `Create` synchronously in `PreOperation`. Adjust the
`PluginRegistration` attribute's message, primary entity, stage, and mode to match your plugin;
review any filters, execution order, and images your scenario needs. See the
[registration attribute reference](https://github.com/DIGITALLNature/DigitallRegistrationPower)
for available settings.

## Optional solution membership

To add the project to an existing .NET solution, run this from the directory containing the
solution:

```powershell
dotnet sln "<existing-solution.slnx>" add (Join-Path "TemplateProject" "TemplateProject.csproj")
```

Use the actual project and solution paths. This changes the local solution, not Dataverse, and is
not required to build the plugin.

## Deploy to Dataverse

Deployment changes the target environment. Review your plugin, package, target environment, and
solution before deploying; configure a connection and use an account with sufficient privileges.

To deploy the starter with the Microsoft Plug-in Registration tool, register the `.nupkg` as a
plugin package in the intended solution, then **manually register the plugin step** using the
settings in `Plugin.cs`. Registration attributes do not create the step in this tool. Add the step
to the solution separately. For updates, select the existing package and use **Update**. See
[package registration](https://learn.microsoft.com/power-platform/developer/howto/cli-create-package#use-the-plug-in-registration-tool)
and [step registration](https://learn.microsoft.com/power-apps/developer/data-platform/register-plug-in#step-registration).

Alternatively, to use `dgtp plugin push`, use a dgtp version that provides this command. Select
the intended dgtp connection and run:

```powershell
dgtp plugin push (Join-Path "bin" (Join-Path "Release" "TemplateProject.1.0.0.nupkg")) --publisher-prefix "<your-publisher-prefix>" --solution "<your-solution-unique-name>"
```

Replace the placeholders with your publisher customization prefix and solution unique name. Use
`--dry-run` first to preview the plan without writing to Dataverse. See the
[dgtp plugin command reference](https://github.com/DIGITALLNature/DigitallPower/blob/beta/docs/reference/commands/plugin.md)
for prerequisites and deployment behavior.

## Create another project

Install or update the template with `dotnet new install Digitall.Plugins.Template`, then generate
another project with `dotnet new digitall-plugin --name Contoso.Plugins --output Contoso.Plugins`.
The namespace defaults to the project name; pass `--namespace Contoso.Dataverse` to choose another.

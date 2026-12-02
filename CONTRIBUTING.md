# Contributing

Install the .NET 10 SDK (10.0.100 or a later 10.0 feature band) and PowerShell 7.
From the repository root, run:

```powershell
& (Join-Path "eng" "Verify-Template.ps1")
```

The check packs and installs the template, generates both namespace modes, builds and
tests each solution, checks script safety and pipeline artifact inputs, and inspects
deployment packages and registration metadata. Output is written under
`artifacts/verification/`.

The `Build and verify template` workflow runs the check on Windows, Linux, and macOS.
Release requires all three checks to pass. The semantic-release workflow requires
authorized `NUGET_TOKEN` and `CI_GITHUB_TOKEN` secrets and repository release permissions.

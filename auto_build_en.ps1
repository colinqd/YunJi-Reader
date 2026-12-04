# Legacy entry point; Android release builds are handled in one place.
[CmdletBinding()]
param([string]$Target, [string]$Flutter)

$ErrorActionPreference = 'Stop'
Write-Warning 'Obsolete entry point. Delegating to build_release.ps1 (Android release; no SDK download).'
& (Join-Path $PSScriptRoot 'build_release.ps1') @PSBoundParameters
exit $LASTEXITCODE

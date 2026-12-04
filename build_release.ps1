[CmdletBinding()]
param(
    [ValidateSet('Apk', 'AppBundle')]
    [string]$Target = 'Apk',
    [string]$Flutter
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if (-not $Flutter) {
    $command = Get-Command flutter -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) { throw '找不到 Flutter。请将 Flutter 加入 PATH，或传入 -Flutter。' }
    $Flutter = $command.Source
} elseif (Test-Path -LiteralPath $Flutter -PathType Leaf) {
    $Flutter = (Resolve-Path -LiteralPath $Flutter).Path
}

$buildTarget = if ($Target -eq 'AppBundle') { 'appbundle' } else { 'apk' }
Push-Location -LiteralPath $PSScriptRoot
try {
    & $Flutter build $buildTarget --release --no-tree-shake-icons
    $exitCode = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $exitCode

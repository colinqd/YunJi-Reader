# Generate Yunji icons - compiles yunji_icon.cs to an EXE and runs it
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$csFile = Join-Path $scriptDir 'yunji_icon.cs'
$exePath = Join-Path $env:TEMP ('yunji_icon_' + [DateTime]::Now.Ticks + '.exe')

$cscPath = 'C:\WINDOWS\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $cscPath)) {
    $cscPath = (Get-Command csc.exe -ErrorAction SilentlyContinue).Source
    if (-not $cscPath) {
        Write-Error 'Cannot find csc.exe'
        exit 1
    }
}

# Compile
& $cscPath /target:exe /out:$exePath /r:System.Drawing.dll /nologo $csFile 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Error 'Compile failed'
    exit 1
}

try {
    & $exePath 'd:\MyProg\Read'
}
finally {
    if (Test-Path $exePath) { Remove-Item $exePath -Force }
}

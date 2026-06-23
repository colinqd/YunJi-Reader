# Windows .dll 编译脚本
# 用法: .\build_windows.ps1 [-Debug]
#
# 前置条件:
#   1. rustup target add x86_64-pc-windows-msvc
#   2. 已安装 MSVC Build Tools (Visual Studio)
#
# 输出目录:
#   ../windows/flutter/ephemeral/.plugin_symlinks/native_core/  (Flutter Windows 插件标准布局)
#   或 target/release/native_core.dll

param(
    [switch]$Debug
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$buildType = if ($Debug) { "debug" } else { "release" }
$target = "x86_64-pc-windows-msvc"

Write-Host "=== Building native_core for Windows ($buildType) ==="

$profileArg = if ($Debug) { "" } else { "--release" }

cargo build --target $target $profileArg

$src = "target/$target/$buildType/native_core.dll"
$sizeMB = [math]::Round((Get-Item $src).Length / 1MB, 2)
Write-Host "  Built: $src ($sizeMB MB)"

$flutterDir = "../../windows/flutter/ephemeral/native_core"
if (Test-Path $flutterDir) {
    Copy-Item $src $flutterDir -Force
    Write-Host "  Copied to: $flutterDir/native_core.dll"
}
else {
    Write-Host "  Flutter Windows dir not found at $flutterDir, skipping copy"
}

$dllOutputDir = "../../build/windows/x64"
if (-not (Test-Path $dllOutputDir)) {
    New-Item -ItemType Directory -Path $dllOutputDir -Force | Out-Null
}
Copy-Item $src "$dllOutputDir/native_core.dll" -Force
Write-Host "  Copied to: $dllOutputDir/native_core.dll"

Write-Host ""
Write-Host "=== Windows build completed ==="

Write-Host ""
Write-Host "To use alongside Flutter Windows app, add to windows/runner/main.cpp:"
Write-Host ""
Write-Host "  // Ensure native_core.dll is in the same directory as the executable"
Write-Host "  // Or bundle it via CMakeLists.txt with:"
Write-Host "  //   install(FILES `$`{CMAKE_BINARY_DIR}/native_core.dll DESTINATION `$`{INSTALL_BUNDLE_LIB_DIR})"
# Flutter SDK 自动化安装和配置脚本

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "    Flutter SDK 自动化安装和配置" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# 检查管理员权限
Write-Host "[1/6] 检查管理员权限..." -ForegroundColor Yellow
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Host "提示: 推荐以管理员权限运行此脚本，以便配置系统环境变量" -ForegroundColor Yellow
    Write-Host ""
}

# 使用 winget 安装 Flutter
Write-Host "[2/6] 检查 Flutter 安装..." -ForegroundColor Yellow
$FlutterInstalled = Get-Command "flutter" -ErrorAction SilentlyContinue
if ($FlutterInstalled) {
    Write-Host "Flutter 已经安装!" -ForegroundColor Green
    Write-Host "版本: $(& flutter --version | Select-Object -First 1)" -ForegroundColor Gray
} else {
    Write-Host "正在使用 winget 安装 Flutter SDK..." -ForegroundColor Yellow
    winget install --id=Google.Flutter -e --accept-source-agreements --accept-package-agreements
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Flutter 安装可能需要手动操作，请检查..." -ForegroundColor Yellow
    }
}

# 刷新环境变量
Write-Host ""
Write-Host "[3/6] 刷新环境变量..." -ForegroundColor Yellow
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")

# 等待 Flutter 命令可用
$FlutterPath = $null
$MaxRetries = 5
$RetryCount = 0
while ($null -eq $FlutterPath -and $RetryCount -lt $MaxRetries) {
    Start-Sleep -Seconds 2
    $FlutterPath = Get-Command "flutter" -ErrorAction SilentlyContinue
    $RetryCount++
}

if (-not $FlutterPath) {
    Write-Host ""
    Write-Host "⚠️  警告: Flutter 命令尚未立即可用" -ForegroundColor Yellow
    Write-Host "请稍等几分钟或重启您的终端/电脑" -ForegroundColor Gray
    Write-Host ""
    Write-Host "为完成安装，请手动执行：" -ForegroundColor Cyan
    Write-Host "  1. 重新打开 PowerShell 或命令行窗口" -ForegroundColor White
    Write-Host "  2. 运行 flutter doctor" -ForegroundColor White
    Write-Host "  3. 运行项目根目录的 build_release.ps1" -ForegroundColor White
    Write-Host ""
    Write-Host "按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit 0
}

Write-Host ""
Write-Host "[4/6] 检查 Flutter 状态..." -ForegroundColor Yellow
flutter --version
if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: Flutter 检查返回了警告" -ForegroundColor Yellow
}

# 运行 flutter doctor 检查环境
Write-Host ""
Write-Host "[5/6] 运行 flutter doctor 检查开发环境..." -ForegroundColor Yellow
Write-Host "(这可能需要几分钟时间)" -ForegroundColor Gray
Write-Host ""
flutter doctor

# 安装项目依赖并尝试构建
Write-Host ""
Write-Host "[6/6] 准备 ReadStone 项目..." -ForegroundColor Yellow
Write-Host ""
if (Test-Path "pubspec.yaml") {
    Write-Host "发现项目配置文件，正在获取依赖..." -ForegroundColor Green
    flutter pub get
    Write-Host ""
    Write-Host "依赖获取完成!" -ForegroundColor Green
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "    Flutter 安装和配置完成!" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "接下来的步骤:" -ForegroundColor Magenta
Write-Host "1. 如果 flutter doctor 报告问题，请修复后继续" -ForegroundColor White
Write-Host "2. 运行项目根目录的 build_release.ps1 来构建应用" -ForegroundColor White
Write-Host "3. 或者运行 flutter run -d windows 直接在开发模式下运行" -ForegroundColor White
Write-Host ""
Write-Host "项目根目录: $(Get-Location)" -ForegroundColor Gray
Write-Host ""
Write-Host "按任意键退出..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

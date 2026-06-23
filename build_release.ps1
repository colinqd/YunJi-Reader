# ReadStone 电子书阅读器 - Windows 发布版本构建脚本

Write-Host "========================================" -ForegroundColor Cyan
Write-Host " ReadStone 电子书阅读器 - 发布构建 " -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# 检查 Flutter 是否可用
Write-Host "[1/6] 检查 Flutter 环境..." -ForegroundColor Yellow
$FlutterAvailable = Get-Command "flutter" -ErrorAction SilentlyContinue
if (-not $FlutterAvailable) {
    Write-Host "错误: Flutter 未安装或未添加到 PATH 环境变量" -ForegroundColor Red
    Write-Host "请安装 Flutter: https://flutter.dev/docs/get-started/install" -ForegroundColor Gray
    exit 1
}

Write-Host "Flutter 检查通过!" -ForegroundColor Green
Write-Host ""

# 清理旧的构建文件
Write-Host "[2/6] 清理旧构建文件..." -ForegroundColor Yellow
flutter clean
if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: 清理操作失败，但我们将继续构建" -ForegroundColor Yellow
}
Write-Host "旧文件清理完成!" -ForegroundColor Green
Write-Host ""

# 获取依赖
Write-Host "[3/6] 获取项目依赖..." -ForegroundColor Yellow
flutter pub get
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: 依赖获取失败" -ForegroundColor Red
    exit 1
}
Write-Host "依赖获取成功!" -ForegroundColor Green
Write-Host ""

# 代码生成
Write-Host "[4/6] 生成代码 (Drift、Freezed)..." -ForegroundColor Yellow
flutter pub run build_runner build --delete-conflicting-outputs
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: 代码生成失败" -ForegroundColor Red
    exit 1
}
Write-Host "代码生成完成!" -ForegroundColor Green
Write-Host ""

# 构建 Windows 发布版本
Write-Host "[5/6] 构建 Windows 发布版本..." -ForegroundColor Yellow
flutter build windows --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: Windows 构建失败" -ForegroundColor Red
    exit 1
}
Write-Host "Windows 发布版本构建成功!" -ForegroundColor Green
Write-Host ""

# 构建 Android 发布版本（可选）
Write-Host "[6/6] 构建 Android 发布版本 (可选)..." -ForegroundColor Yellow
$BuildAndroid = Read-Host "是否构建 Android APK? (y/n) [默认: n]"
if ($BuildAndroid -eq "y" -or $BuildAndroid -eq "Y") {
    flutter build apk --release
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Android APK 构建成功!" -ForegroundColor Green
    } else {
        Write-Host "警告: Android 构建失败" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host " 构建完成!" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# 显示输出位置
$WindowsOutput = Get-ChildItem "build\windows\runner\Release" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($WindowsOutput) {
    Write-Host "Windows 发布版本位置:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path 'build\windows\runner\Release')" -ForegroundColor White
}

$AndroidOutput = Get-ChildItem "build\app\outputs\flutter-apk" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($AndroidOutput) {
    Write-Host "Android APK 位置:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path 'build\app\outputs\flutter-apk\app-release.apk' -ErrorAction SilentlyContinue)" -ForegroundColor White
}

Write-Host ""
Write-Host "按任意键退出..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

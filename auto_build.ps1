# ReadStone 完全自动化构建脚本
# 这个脚本会直接下载 Flutter SDK 并构建项目！

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ReadStone 电子书阅读器 - 自动化构建" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$FlutterDir = "C:\flutter_quick"
$FlutterZip = "$env:TEMP\flutter_sdk.zip"
$FlutterBin = "$FlutterDir\bin\flutter.bat"
$PubBin = "$FlutterDir\bin\pub.bat"
$DartBin = "$FlutterDir\bin\dart.exe"

# 第一步：检查是否需要下载 Flutter
if (Test-Path $FlutterBin) {
    Write-Host "[1/8] Flutter 已存在，跳过下载" -ForegroundColor Green
} else {
    Write-Host "[1/8] 正在下载 Flutter SDK..." -ForegroundColor Yellow
    
    # 创建目录
    if (-not (Test-Path $FlutterDir)) {
        New-Item -ItemType Directory -Path $FlutterDir -Force | Out-Null
    }
    
    # 下载 Flutter SDK（Stable Windows 版本）
    $FlutterUrl = "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_3.22.0-stable.zip"
    
    Write-Host "从 $FlutterUrl 下载..." -ForegroundColor Gray
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $FlutterUrl -OutFile $FlutterZip -UseBasicParsing
        
        Write-Host "[2/8] 解压 Flutter SDK..." -ForegroundColor Yellow
        Expand-Archive -Path $FlutterZip -DestinationPath $env:TEMP -Force
        
        # 移动到目标位置
        $ExtractedPath = Join-Path $env:TEMP "flutter"
        if (Test-Path $ExtractedPath) {
            Move-Item -Path "$ExtractedPath\*" -Destination $FlutterDir -Force
            Remove-Item $ExtractedPath -Recurse -Force
        }
        
        Remove-Item $FlutterZip -Force -ErrorAction SilentlyContinue
        Write-Host "Flutter SDK 下载和安装完成!" -ForegroundColor Green
    } catch {
        Write-Host "⚠️  下载失败！请手动下载" -ForegroundColor Red
        Write-Host "访问: https://flutter.dev/docs/get-started/install/windows" -ForegroundColor Yellow
        Write-Host ""
        exit 1
    }
}

# 第二步：验证 Flutter 是否可用
Write-Host ""
Write-Host "[3/8] 验证 Flutter..." -ForegroundColor Yellow
if (-not (Test-Path $FlutterBin)) {
    Write-Host "错误: Flutter 未正确安装！" -ForegroundColor Red
    exit 1
}

Write-Host "Flutter 准备就绪!" -ForegroundColor Green

# 第三步：将 Flutter 临时添加到 PATH
$env:Path = "$FlutterDir\bin;" + $env:Path

# 第四步：清理项目
Write-Host ""
Write-Host "[4/8] 清理旧构建..." -ForegroundColor Yellow
& $FlutterBin clean

# 第五步：获取依赖
Write-Host ""
Write-Host "[5/8] 获取项目依赖..." -ForegroundColor Yellow
& $FlutterBin pub get

if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: 依赖获取有问题，但继续" -ForegroundColor Yellow
}

# 第六步：代码生成
Write-Host ""
Write-Host "[6/8] 生成代码 (Drift、Freezed)..." -ForegroundColor Yellow
& $DartBin pub run build_runner build --delete-conflicting-outputs

if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: 代码生成有问题，但继续" -ForegroundColor Yellow
}

# 第七步：构建 Windows 发布版本
Write-Host ""
Write-Host "[7/8] 构建 Windows 发布版本..." -ForegroundColor Yellow
& $FlutterBin build windows --release

# 第八步：完成
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   构建完成!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan

# 检查输出
if (Test-Path "build\windows\runner\Release\readstone.exe") {
    Write-Host ""
    Write-Host "🎉 应用程序已成功构建!" -ForegroundColor Green
    Write-Host ""
    Write-Host "位置:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path "build\windows\runner\Release")" -ForegroundColor White
    Write-Host ""
    Write-Host "文件名: readstone.exe" -ForegroundColor White
} else {
    Write-Host ""
    Write-Host "⚠️  构建可能未完全成功" -ForegroundColor Yellow
    Write-Host "请运行 flutter doctor 检查您的开发环境" -ForegroundColor Gray
    Write-Host "您可能需要安装 Visual Studio 2022" -ForegroundColor Gray
}

Write-Host ""
Write-Host "按任意键退出..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

# ReadStone - Complete Download and Build Script
# This script will download Flutter and build the project automatically

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ReadStone - Download and Build" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Configuration
$FlutterDir = "D:\MyProg\Read\flutter_sdk"  # Put it right in project folder for simplicity
$FlutterZip = "$env:TEMP\flutter_sdk.zip"
$FlutterBin = "$FlutterDir\flutter\bin\flutter.bat"
$FlutterStableUrl = "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_3.22.0-stable.zip"

Write-Host "Target directory: $FlutterDir" -ForegroundColor Gray
Write-Host ""

# Check if we already have Flutter
if (Test-Path $FlutterBin) {
    Write-Host "[1/8] Flutter SDK already exists!" -ForegroundColor Green
} else {
    Write-Host "[1/8] Downloading Flutter SDK (this may take a while)..." -ForegroundColor Yellow
    Write-Host "From: $FlutterStableUrl" -ForegroundColor Gray
    Write-Host ""

    # Create directory
    if (-not (Test-Path $FlutterDir)) {
        New-Item -ItemType Directory -Path $FlutterDir -Force | Out-Null
    }

    # Download
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $FlutterStableUrl -OutFile $FlutterZip -UseBasicParsing
        Write-Host "Download complete!" -ForegroundColor Green
        Write-Host ""
    } catch {
        Write-Host "ERROR: Download failed! Please download manually." -ForegroundColor Red
        Write-Host "Visit: https://flutter.dev/docs/get-started/install/windows" -ForegroundColor Yellow
        Write-Host ""
        Write-Host "Press any key to exit..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit 1
    }

    # Extract
    Write-Host "[2/8] Extracting Flutter SDK..." -ForegroundColor Yellow
    Expand-Archive -Path $FlutterZip -DestinationPath $FlutterDir -Force

    Write-Host "Flutter extracted successfully!" -ForegroundColor Green
    Write-Host ""

    # Clean up zip
    Remove-Item $FlutterZip -Force -ErrorAction SilentlyContinue
}

# Verify Flutter
Write-Host "[3/8] Verifying Flutter..." -ForegroundColor Yellow
if (-not (Test-Path $FlutterBin)) {
    Write-Host "ERROR: Flutter not found!" -ForegroundColor Red
    exit 1
}
Write-Host "Flutter SDK found at: $FlutterDir" -ForegroundColor Green
Write-Host ""

# Add Flutter to PATH for this session
$env:Path = "$FlutterDir\flutter\bin;$env:Path"

# Clean project
Write-Host "[4/8] Cleaning old builds..." -ForegroundColor Yellow
& $FlutterBin clean
Write-Host "Clean complete!" -ForegroundColor Green
Write-Host ""

# Get dependencies
Write-Host "[5/8] Getting project dependencies..." -ForegroundColor Yellow
& $FlutterBin pub get
if ($LASTEXITCODE -ne 0) {
    Write-Host "WARNING: Dependencies may have issues" -ForegroundColor Yellow
}
Write-Host "Dependencies done!" -ForegroundColor Green
Write-Host ""

# Generate code
Write-Host "[6/8] Generating code (Drift/Freezed)..." -ForegroundColor Yellow
& $FlutterBin pub run build_runner build --delete-conflicting-outputs
Write-Host "Code generation complete!" -ForegroundColor Green
Write-Host ""

# Build Windows
Write-Host "[7/8] Building Windows Release..." -ForegroundColor Yellow
& $FlutterBin build windows --release
Write-Host "Build complete!" -ForegroundColor Green
Write-Host ""

# Check result
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Process Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$BuildPath = "build\windows\runner\Release\readstone.exe"
if (Test-Path $BuildPath) {
    Write-Host "🎉 SUCCESS! App has been built!" -ForegroundColor Green
    Write-Host ""
    Write-Host "Location:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path "build\windows\runner\Release")" -ForegroundColor White
    Write-Host ""
    Write-Host "File:" -ForegroundColor Magenta
    Write-Host "  readstone.exe" -ForegroundColor White
} else {
    Write-Host "Build may not have completed." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Common issues to check:" -ForegroundColor Gray
    Write-Host "  - Install Visual Studio 2022 with C++ Desktop Development workload" -ForegroundColor Gray
    Write-Host "  - Run 'flutter doctor' to check issues" -ForegroundColor Gray
}

Write-Host ""
Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

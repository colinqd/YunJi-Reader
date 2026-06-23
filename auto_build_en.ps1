# ReadStone Full Auto Build Script
# Downloads Flutter SDK and builds the project!

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ReadStone - Automated Build" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$FlutterDir = "C:\flutter_quick"
$FlutterZip = "$env:TEMP\flutter_sdk.zip"
$FlutterBin = "$FlutterDir\bin\flutter.bat"
$PubBin = "$FlutterDir\bin\pub.bat"
$DartBin = "$FlutterDir\bin\dart.exe"

# Step 1: Check if we need to download Flutter
if (Test-Path $FlutterBin) {
    Write-Host "[1/8] Flutter already exists, skipping download" -ForegroundColor Green
} else {
    Write-Host "[1/8] Downloading Flutter SDK..." -ForegroundColor Yellow
    
    # Create directory
    if (-not (Test-Path $FlutterDir)) {
        New-Item -ItemType Directory -Path $FlutterDir -Force | Out-Null
    }
    
    # Download Flutter SDK (Stable Windows version)
    $FlutterUrl = "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_3.22.0-stable.zip"
    
    Write-Host "Downloading from $FlutterUrl..." -ForegroundColor Gray
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $FlutterUrl -OutFile $FlutterZip -UseBasicParsing
        
        Write-Host "[2/8] Extracting Flutter SDK..." -ForegroundColor Yellow
        Expand-Archive -Path $FlutterZip -DestinationPath $env:TEMP -Force
        
        # Move to our target location
        $ExtractedPath = Join-Path $env:TEMP "flutter"
        if (Test-Path $ExtractedPath) {
            Move-Item -Path "$ExtractedPath\*" -Destination $FlutterDir -Force
            Remove-Item $ExtractedPath -Recurse -Force
        }
        
        Remove-Item $FlutterZip -Force -ErrorAction SilentlyContinue
        Write-Host "Flutter SDK downloaded and installed!" -ForegroundColor Green
    } catch {
        Write-Host "WARNING: Download failed! Please download manually" -ForegroundColor Red
        Write-Host "Visit: https://flutter.dev/docs/get-started/install/windows" -ForegroundColor Yellow
        Write-Host ""
        exit 1
    }
}

# Step 2: Verify Flutter
Write-Host ""
Write-Host "[3/8] Verifying Flutter..." -ForegroundColor Yellow
if (-not (Test-Path $FlutterBin)) {
    Write-Host "ERROR: Flutter not properly installed!" -ForegroundColor Red
    exit 1
}

Write-Host "Flutter is ready!" -ForegroundColor Green

# Step 3: Add Flutter to PATH temporarily
$env:Path = "$FlutterDir\bin;" + $env:Path

# Step 4: Clean project
Write-Host ""
Write-Host "[4/8] Cleaning old builds..." -ForegroundColor Yellow
& $FlutterBin clean

# Step 5: Get dependencies
Write-Host ""
Write-Host "[5/8] Getting dependencies..." -ForegroundColor Yellow
& $FlutterBin pub get

if ($LASTEXITCODE -ne 0) {
    Write-Host "WARNING: Dependencies had issues, continuing anyway" -ForegroundColor Yellow
}

# Step 6: Generate code
Write-Host ""
Write-Host "[6/8] Generating code (Drift, Freezed)..." -ForegroundColor Yellow
& $DartBin pub run build_runner build --delete-conflicting-outputs

if ($LASTEXITCODE -ne 0) {
    Write-Host "WARNING: Code generation had issues, continuing anyway" -ForegroundColor Yellow
}

# Step 7: Build Windows release
Write-Host ""
Write-Host "[7/8] Building Windows Release..." -ForegroundColor Yellow
& $FlutterBin build windows --release

# Step 8: Complete
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Build Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan

# Check output
if (Test-Path "build\windows\runner\Release\readstone.exe") {
    Write-Host ""
    Write-Host "Great success! Your app has been built!" -ForegroundColor Green
    Write-Host ""
    Write-Host "Location:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path "build\windows\runner\Release")" -ForegroundColor White
    Write-Host ""
    Write-Host "File: readstone.exe" -ForegroundColor White
} else {
    Write-Host ""
    Write-Host "Build may not have completed successfully" -ForegroundColor Yellow
    Write-Host "You may need to install Visual Studio 2022 with C++ tools" -ForegroundColor Gray
}

Write-Host ""
Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

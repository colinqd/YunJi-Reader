# ReadStone - Build with Puro Script
# This script uses Puro to manage Flutter SDK

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ReadStone - Puro Build" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Puro path
$PuroExe = "C:\Users\DHL\AppData\Local\Microsoft\WinGet\Packages\pingbird.Puro_Microsoft.Winget.Source_8wekyb3d8bbwe\puro.exe"

# Step 1: Verify Puro exists
Write-Host "[1/6] Verifying Puro..." -ForegroundColor Yellow
if (-not (Test-Path $PuroExe)) {
    Write-Host "ERROR: Puro not found!" -ForegroundColor Red
    Write-Host "Please install Puro first: winget install puro" -ForegroundColor Yellow
    exit 1
}
Write-Host "Puro found!" -ForegroundColor Green

# Step 2: Install Flutter Stable using Puro
Write-Host ""
Write-Host "[2/6] Installing Flutter Stable..." -ForegroundColor Yellow
Write-Host "This may take a few minutes..." -ForegroundColor Gray

# We'll create a simple Puro environment
try {
    & $PuroExe create stable --force
    Write-Host "Flutter Stable installed/updated!" -ForegroundColor Green
} catch {
    Write-Host "Creating Puro environment failed. Continuing anyway..." -ForegroundColor Yellow
}

# Step 3: Clean old builds
Write-Host ""
Write-Host "[3/6] Cleaning project..." -ForegroundColor Yellow
& $PuroExe flutter clean

# Step 4: Get dependencies
Write-Host ""
Write-Host "[4/6] Getting dependencies..." -ForegroundColor Yellow
& $PuroExe flutter pub get

# Step 5: Generate code
Write-Host ""
Write-Host "[5/6] Generating code..." -ForegroundColor Yellow
& $PuroExe dart pub run build_runner build --delete-conflicting-outputs

# Step 6: Build Windows
Write-Host ""
Write-Host "[6/6] Building Windows Release..." -ForegroundColor Yellow
& $PuroExe flutter build windows --release

# Check result
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Build Process Complete" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

if (Test-Path "build\windows\runner\Release\readstone.exe") {
    Write-Host "Great success! App built successfully!" -ForegroundColor Green
    Write-Host ""
    Write-Host "Output location:" -ForegroundColor Magenta
    Write-Host "  $(Resolve-Path "build\windows\runner\Release")" -ForegroundColor White
} else {
    Write-Host "Build didn't produce expected output" -ForegroundColor Yellow
    Write-Host "You may need Visual Studio 2022 with C++ tools" -ForegroundColor Gray
    Write-Host "Run & $PuroExe flutter doctor to check" -ForegroundColor Gray
}

Write-Host ""
Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

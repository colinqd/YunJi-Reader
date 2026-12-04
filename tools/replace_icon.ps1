# 直接使用 D:\icon.png 作为源图，缩放到所有 Android 密度
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$srcPath = 'D:\icon.png'
$baseDir = 'd:\MyProg\Read'

# 1. 复制到 assets 作为源图
$assetPath = Join-Path $baseDir 'assets\app_icon_source.png'
Copy-Item $srcPath $assetPath -Force
Write-Host "Source copied: $assetPath"

# 2. 加载源图
$src = [System.Drawing.Image]::FromFile($srcPath)
Write-Host "Source size: $($src.Width)x$($src.Height)"

# 3. 缩放到各 Android 密度
$densities = @(
    @{ name = 'mipmap-mdpi';    size = 48  },
    @{ name = 'mipmap-hdpi';    size = 72  },
    @{ name = 'mipmap-xhdpi';   size = 96  },
    @{ name = 'mipmap-xxhdpi';  size = 144 },
    @{ name = 'mipmap-xxxhdpi'; size = 192 }
)

foreach ($d in $densities) {
    $outDir = Join-Path $baseDir "android\app\src\main\res\$($d.name)"
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
    $outPath = Join-Path $outDir 'ic_launcher.png'

    $target = New-Object System.Drawing.Bitmap($d.size, $d.size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($target)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.DrawImage($src, 0, 0, $d.size, $d.size)

    $target.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host "  [$($d.name)] $outPath ($($d.size)x$($d.size))"

    $g.Dispose()
    $target.Dispose()
}

$src.Dispose()
Write-Host "Done!"

# Resize source 1024x1024 PNG into Android mipmap densities
Add-Type -AssemblyName System.Drawing

$src = "d:\MyProg\Read\assets\app_icon_source.png"

# mipmap-XXX -> size
$targets = @{
    "mipmap-mdpi"    = 48
    "mipmap-hdpi"    = 72
    "mipmap-xhdpi"   = 96
    "mipmap-xxhdpi"  = 144
    "mipmap-xxxhdpi" = 192
}

$base = "d:\MyProg\Read\android\app\src\main\res"

# Load source
$srcImg = [System.Drawing.Image]::FromFile($src)
Write-Host "Source: $($srcImg.Width)x$($srcImg.Height)"

foreach ($folder in $targets.Keys) {
    $size = $targets[$folder]
    $dst  = Join-Path (Join-Path $base $folder) "ic_launcher.png"
    $bmp  = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g    = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($srcImg, 0, 0, $size, $size)
    $bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
    $info = Get-Item $dst
    Write-Host ("{0,-18} {1,3}x{1,-3} -> {2}  ({3} bytes)" -f $folder, $size, $dst, $info.Length)
}

$srcImg.Dispose()
Write-Host "Done."

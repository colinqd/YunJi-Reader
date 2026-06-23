# Generate "Yun Bian" app icon (1024x1024) using GDI+
Add-Type -AssemblyName System.Drawing

# --- Color palette (hex) ---
$deepGreen  = [System.Drawing.Color]::FromArgb(255, 45, 95, 63)
$grassGreen = [System.Drawing.Color]::FromArgb(255, 74, 124, 89)
$lightGreen = [System.Drawing.Color]::FromArgb(255, 143, 188, 143)
$darkInk    = [System.Drawing.Color]::FromArgb(255, 32, 70, 46)

# --- Source size ---
$srcSize = 1024
$bmp = New-Object System.Drawing.Bitmap $srcSize, $srcSize, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g   = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

# --- Background: very light green gradient on white ---
$g.Clear([System.Drawing.Color]::White)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.PointF 0, 0),
    (New-Object System.Drawing.PointF $srcSize, $srcSize),
    [System.Drawing.Color]::FromArgb(255, 252, 254, 252),
    [System.Drawing.Color]::FromArgb(255, 244, 250, 244))
$g.FillRectangle($bgBrush, 0, 0, $srcSize, $srcSize)
$bgBrush.Dispose()

# --- Helper: smooth leaf ---
function Draw-Leaf {
    param(
        [System.Drawing.Graphics]$gfx,
        [float]$cx, [float]$cy, [float]$length, [float]$width,
        [float]$angleDeg, [System.Drawing.Color]$color
    )
    $state = $gfx.Save()
    $gfx.TranslateTransform($cx, $cy)
    $gfx.RotateTransform($angleDeg)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddBezier(0, 0,           $length*0.3, -$width*0.55, $length*0.75, -$width*0.35, $length, 0)
    $path.AddBezier($length, 0,      $length*0.75,  $width*0.35, $length*0.3,  $width*0.55, 0, 0)
    $path.CloseFigure()
    $brush = New-Object System.Drawing.SolidBrush $color
    $gfx.FillPath($brush, $path)
    $brush.Dispose()
    $path.Dispose()
    $vein = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(120, 32, 70, 46)), ([single]($length*0.012))
    $vein.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $vein.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $gfx.DrawLine($vein, 0, 0, $length, 0)
    $vein.Dispose()
    $gfx.Restore($state)
}

# --- Helper: berry dot ---
function Draw-Berry {
    param(
        [System.Drawing.Graphics]$gfx,
        [float]$cx, [float]$cy, [float]$r,
        [System.Drawing.Color]$color
    )
    $brush = New-Object System.Drawing.SolidBrush $color
    $gfx.FillEllipse($brush, $cx-$r, $cy-$r, 2*$r, 2*$r)
    $brush.Dispose()
}

# --- Decorative leaves in corners ---
Draw-Leaf -gfx $g -cx 130 -cy 140 -length 280 -width 110 -angleDeg 35  -color $lightGreen
Draw-Leaf -gfx $g -cx 200 -cy 220 -length 220 -width 80  -angleDeg 65  -color $grassGreen
Draw-Berry -gfx $g -cx 195 -cy 195 -r 18 -color $deepGreen
Draw-Berry -gfx $g -cx 175 -cy 235 -r 12 -color $grassGreen

Draw-Leaf -gfx $g -cx 894 -cy 140 -length 280 -width 110 -angleDeg 145 -color $lightGreen
Draw-Leaf -gfx $g -cx 824 -cy 220 -length 220 -width 80  -angleDeg 115 -color $grassGreen
Draw-Berry -gfx $g -cx 829 -cy 195 -r 18 -color $deepGreen
Draw-Berry -gfx $g -cx 849 -cy 235 -r 12 -color $grassGreen

Draw-Leaf -gfx $g -cx 130 -cy 884 -length 220 -width 85  -angleDeg -35  -color $grassGreen
Draw-Leaf -gfx $g -cx 894 -cy 884 -length 220 -width 85  -angleDeg -145 -color $grassGreen

# --- Decorative vines (Bezier curves) ---
$vPen = New-Object System.Drawing.Pen $grassGreen, ([single]4)
$vPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$vPen.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
$vPath1 = New-Object System.Drawing.Drawing2D.GraphicsPath
$vPath1.AddBezier(60, 512, 180, 360, 240, 660, 360, 512)
$g.DrawPath($vPen, $vPath1)
$vPath1.Dispose()
$vPath2 = New-Object System.Drawing.Drawing2D.GraphicsPath
$vPath2.AddBezier(964, 512, 844, 360, 784, 660, 664, 512)
$g.DrawPath($vPen, $vPath2)
$vPath2.Dispose()
$vPen.Dispose()

# --- Centered Chinese character (yun, U+82B1) ---
$charFont = New-Object System.Drawing.Font("FangZheng Lanting DaHei Jianti", 540, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$textBrush = New-Object System.Drawing.SolidBrush $darkInk
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment     = [System.Drawing.StringAlignment]::Center
$sf.LineAlignment = [System.Drawing.StringAlignment]::Center
$rect = New-Object System.Drawing.RectangleF 0, 0, $srcSize, $srcSize
$yunChar = [char]0x82B2
$g.DrawString($yunChar, $charFont, $textBrush, $rect, $sf)
$charFont.Dispose()
$textBrush.Dispose()
$sf.Dispose()

# --- Sprout on top of the character ---
Draw-Leaf -gfx $g -cx 512 -cy 280 -length 120 -width 50 -angleDeg -10 -color $grassGreen
Draw-Leaf -gfx $g -cx 540 -cy 320 -length 90  -width 38 -angleDeg 30  -color $deepGreen

# --- Save source PNG ---
$srcPath = "d:\MyProg\Read\assets\app_icon_source.png"
$bmp.Save($srcPath, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
Write-Host "Source saved: $srcPath"
Get-Item $srcPath | Select-Object FullName, Length

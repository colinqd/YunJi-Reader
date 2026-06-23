Add-Type -AssemblyName System.Drawing
$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::White)

$ink = [System.Drawing.Color]::FromArgb(26, 79, 140)
$penMain = New-Object System.Drawing.Pen($ink, 14)

# 圆
$cx = 512; $cy = 512; $rOuter = 470
$g.DrawEllipse($penMain, 42, 42, 940, 940)

# 一条贯穿圆心的水平线
$g.DrawLine($penMain, 100, 512, 924, 512)

# 在右侧画一个 100x100 的填充方块，确认 FillPath 工作
$brush = New-Object System.Drawing.SolidBrush($ink)
$g.FillRectangle($brush, 700, 100, 100, 100)

# 在左侧画一个填充的椭圆
$g.FillEllipse($brush, 100, 700, 100, 100)

$out = 'd:\MyProg\Read\assets\tmp\test_layout.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out"
$g.Dispose(); $bmp.Dispose(); $penMain.Dispose(); $brush.Dispose()

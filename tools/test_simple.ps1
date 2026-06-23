Add-Type -AssemblyName System.Drawing
$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::White)

$ink = [System.Drawing.Color]::FromArgb(26, 79, 140)
$pen = New-Object System.Drawing.Pen($ink, 14)

# 一个圆心 (512, 512), 半径 470 的圆
$g.DrawEllipse($pen, 42, 42, 940, 940)

# 一条水平线穿过中心
$g.DrawLine($pen, 100, 512, 924, 512)

# 测试点
$red = [System.Drawing.Color]::Red
$brush = New-Object System.Drawing.SolidBrush $red
$g.FillEllipse($brush, 510, 510, 4, 4)

$out = 'd:\MyProg\Read\assets\tmp\test_simple.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out"
$g.Dispose(); $bmp.Dispose(); $pen.Dispose(); $brush.Dispose()

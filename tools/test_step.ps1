Add-Type -AssemblyName System.Drawing
$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::White)

$ink = [System.Drawing.Color]::FromArgb(26, 79, 140)
$penMain = New-Object System.Drawing.Pen $ink ([single]14)

# 1) 圆 (先确认它正确)
$g.DrawEllipse($penMain, 42, 42, 940, 940)
Write-Host "Step 1: circle drawn"

$out1 = 'd:\MyProg\Read\assets\tmp\step1.png'
$bmp.Save($out1, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out1"

# 2) 测试简单矩形填充 - 看看 FillRectangle 是否工作
$brush1 = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(200, 200, 0))
$g.FillRectangle($brush1, 100, 100, 200, 200)
Write-Host "Step 2: rect filled"
$out2 = 'd:\MyProg\Read\assets\tmp\step2.png'
$bmp.Save($out2, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out2"

# 3) 测试 GraphicsPath
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddBezier(400, 400, 500, 300, 600, 500, 700, 400)
$path.CloseFigure()
$brush2 = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(0, 200, 0))
$g.FillPath($brush2, $path)
Write-Host "Step 3: path filled"
$out3 = 'd:\MyProg\Read\assets\tmp\step3.png'
$bmp.Save($out3, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out3"

$g.Dispose(); $bmp.Dispose()
$brush1.Dispose(); $brush2.Dispose()
$penMain.Dispose()

Add-Type -AssemblyName System.Drawing
$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::White)

$ink = [System.Drawing.Color]::FromArgb(26, 79, 140)
$pen = New-Object System.Drawing.Pen($ink, 14)

# 圆 (已知正确)
$g.DrawEllipse($pen, 42, 42, 940, 940)

# 简单的 path - 用 [type] 加速器
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
Write-Host "Path after New: $($null -eq $path) ; type=$($path.GetType().FullName)"
$path.StartFigure()
Write-Host "Path after StartFigure: $($null -eq $path)"
$path.AddLine(262, 412, 442, 412)
$path.AddLine(442, 412, 442, 692)
$path.AddLine(442, 692, 262, 692)
$path.AddLine(262, 692, 262, 412)
$path.CloseFigure()
Write-Host "Path after CloseFigure: $($null -eq $path)"
$g.DrawPath($pen, $path)

# 一个水平参考线
$g.DrawLine($pen, 100, 512, 924, 512)

# 在 (442, 552) 放个测试点
$brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 0))
$g.FillEllipse($brush, 440, 550, 4, 4)

$out = 'd:\MyProg\Read\assets\tmp\test_path.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out"
$g.Dispose(); $bmp.Dispose(); $pen.Dispose(); $brush.Dispose(); $path.Dispose()

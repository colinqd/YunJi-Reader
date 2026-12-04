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
$g.DrawEllipse($penMain, 42, 42, 940, 940)

# 测试 1: DrawLine (int 版本)
$g.DrawLine($penMain, 100, 512, 924, 512)

# 测试 2: DrawLine (float 版本)
$g.DrawLine($penMain, [single]100, [single]200, [single]924, [single]200)

# 测试 3: 竖线
$g.DrawLine($penMain, 512, 100, 512, 924)

# 测试 4: 用 Point
$p1 = New-Object System.Drawing.Point(100, 300)
$p2 = New-Object System.Drawing.Point(924, 300)
$g.DrawLine($penMain, $p1, $p2)

# 测试 5: GraphicsPath 线
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddLine(100, 400, 924, 400)
$g.DrawPath($penMain, $path)

$out = 'd:\MyProg\Read\assets\tmp\test_lines.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved $out"
$g.Dispose(); $bmp.Dispose(); $penMain.Dispose(); $path.Dispose()

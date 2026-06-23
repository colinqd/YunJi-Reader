# 生成 芸编 应用图标 1024x1024
# 设计: 翻开的书本 + 从书本中生长的蓝色藤蔓叶束
# 颜色: 白背景, 多种蓝/青蓝渐变叶片, 深蓝藤蔓

Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::White)

# 颜色
$colVeryLight = [System.Drawing.Color]::FromArgb(140, 185, 220)
$colLight = [System.Drawing.Color]::FromArgb(95, 150, 195)
$colMedium = [System.Drawing.Color]::FromArgb(40, 100, 155)
$colDark = [System.Drawing.Color]::FromArgb(20, 70, 125)
$colVeryDark = [System.Drawing.Color]::FromArgb(10, 45, 90)

# ---- 书本 ----
# 左侧书页 (闭合贝塞尔曲线)
$lbp = New-Object System.Drawing.Drawing2D.GraphicsPath
$lbp.StartFigure()
$lbp.AddBezier(512, 870, 400, 870, 230, 820, 160, 780)
$lbp.AddBezier(160, 780, 200, 860, 380, 910, 512, 900)
$lbp.CloseFigure()

$p1a = New-Object System.Drawing.Point(160, 780)
$p1b = New-Object System.Drawing.Point(512, 910)
$lg1 = New-Object System.Drawing.Drawing2D.LinearGradientBrush($p1a, $p1b, $colLight, $colDark)
$g.FillPath($lg1, $lbp)
$penDark = New-Object System.Drawing.Pen($colVeryDark, 8)
$g.DrawPath($penDark, $lbp)

# 右侧书页
$rbp = New-Object System.Drawing.Drawing2D.GraphicsPath
$rbp.StartFigure()
$rbp.AddBezier(512, 870, 620, 870, 800, 820, 864, 780)
$rbp.AddBezier(864, 780, 820, 860, 640, 910, 512, 900)
$rbp.CloseFigure()

$p2a = New-Object System.Drawing.Point(864, 780)
$p2b = New-Object System.Drawing.Point(512, 910)
$lg2 = New-Object System.Drawing.Drawing2D.LinearGradientBrush($p2a, $p2b, $colMedium, $colVeryDark)
$g.FillPath($lg2, $rbp)
$g.DrawPath($penDark, $rbp)

# 书脊
$spineBrush = New-Object System.Drawing.SolidBrush($colVeryDark)
$g.FillRectangle($spineBrush, 492, 870, 40, 40)

# 书页横线
$pagePen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 5)
for ($i = 0; $i -lt 4; $i++) {
    $y = 810 + ($i * 20)
    $sx = 250 + ($i * 40)
    $g.DrawLine($pagePen, $sx, ($y - 15), 490, ($y + 20))
    $sx2 = 774 - ($i * 40)
    $g.DrawLine($pagePen, 534, ($y + 20), $sx2, ($y - 15))
}

# ---- 主茎/藤蔓 ----
$stemPen = New-Object System.Drawing.Pen($colVeryDark, 16)
$g.DrawLine($stemPen, 500, 880, 512, 400)
$g.DrawLine($stemPen, 500, 560, 330, 440)
$g.DrawLine($stemPen, 512, 510, 690, 380)
$g.DrawLine($stemPen, 500, 650, 370, 710)
$g.DrawLine($stemPen, 512, 680, 650, 730)
$g.DrawLine($stemPen, 512, 460, 560, 320)
$g.DrawLine($stemPen, 505, 440, 450, 340)

# ---- 叶子绘制函数 ----
function Add-Leaf {
    param($gx, $cx, $cy, $w, $h, $angle, $fill, $outline)

    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $x = $cx - ($w / 2)
    $y = $cy - ($h / 2)
    $rect = New-Object System.Drawing.RectangleF($x, $y, $w, $h)
    $path.AddEllipse($rect)

    $mx = New-Object System.Drawing.Drawing2D.Matrix
    $pt = New-Object System.Drawing.PointF($cx, $cy)
    $mx.RotateAt($angle, $pt)
    $path.Transform($mx)

    $brush = New-Object System.Drawing.SolidBrush($fill)
    $gx.FillPath($brush, $path)

    $oPen = New-Object System.Drawing.Pen($outline, 4)
    $gx.DrawPath($oPen, $path)

    # 叶脉: 白色中线
    $vPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3)
    $half = ($h / 2) - 8
    $gx.DrawLine($vPen, $cx, ($cy - ($half * 0.7)), $cx, ($cy + ($half * 0.3)))

    $vPen.Dispose()
    $oPen.Dispose()
    $brush.Dispose()
    $path.Dispose()
    $mx.Dispose()
}

# ---- 叶子布局 ----
# (x, y, 宽, 高, 角度, 填充色, 轮廓色)
$leaves = @(
    # 左上淡蓝色大叶子
    ,@(310, 330, 180, 115, -35, $colVeryLight, $colDark)
    ,@(290, 460, 200, 130, -20, $colLight, $colDark)
    ,@(360, 570, 170, 110, -25, $colVeryLight, $colDark)
    ,@(270, 600, 145, 90, -50, $colLight, $colDark)

    # 右上深蓝色大叶子
    ,@(720, 310, 220, 150, 35, $colDark, $colVeryDark)
    ,@(740, 440, 200, 140, 45, $colMedium, $colVeryDark)
    ,@(680, 560, 185, 120, 25, $colDark, $colVeryDark)
    ,@(775, 580, 165, 105, 55, $colMedium, $colVeryDark)

    # 中间顶部叶子
    ,@(475, 290, 140, 95, -55, $colMedium, $colVeryDark)
    ,@(565, 265, 155, 100, 55, $colDark, $colVeryDark)

    # 书本附近装饰
    ,@(390, 720, 175, 85, 15, $colVeryLight, $colDark)
    ,@(655, 735, 185, 90, -10, $colMedium, $colVeryDark)

    # 中间叶子
    ,@(440, 430, 105, 75, -65, $colLight, $colDark)
    ,@(600, 440, 115, 80, 65, $colMedium, $colVeryDark)
    ,@(500, 370, 95, 65, -30, $colDark, $colVeryDark)
)

foreach ($leaf in $leaves) {
    Add-Leaf $g $leaf[0] $leaf[1] $leaf[2] $leaf[3] $leaf[4] $leaf[5] $leaf[6]
}

# ---- 底部打结 ----
$g.FillEllipse($spineBrush, 465, 855, 95, 55)
$tiePen = New-Object System.Drawing.Pen($colVeryDark, 14)
$g.DrawLine($tiePen, 470, 878, 445, 960)
$g.DrawLine($tiePen, 490, 880, 480, 965)
$g.DrawLine($tiePen, 525, 880, 535, 965)
$g.DrawLine($tiePen, 545, 878, 565, 960)

# ---- 保存 ----
$outputPath = "d:\MyProg\Read\assets\app_icon_source.png"
$bmp.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Icon saved: $outputPath ($($bmp.Width)x$($bmp.Height))"

# 清理
$g.Dispose()
$bmp.Dispose()
$penDark.Dispose()
$stemPen.Dispose()
$tiePen.Dispose()
$pagePen.Dispose()
$spineBrush.Dispose()
$lg1.Dispose()
$lg2.Dispose()

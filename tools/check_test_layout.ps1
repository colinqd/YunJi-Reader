Add-Type -AssemblyName System.Drawing
$img = [System.Drawing.Bitmap]::FromFile('d:\MyProg\Read\assets\tmp\test_layout.png')
Write-Host "Size: $($img.Width)x$($img.Height)"

# 多个点的颜色
$points = @(
    @(512, 512, "center"),
    @(300, 512, "line_left"),
    @(700, 512, "line_mid"),
    @(900, 512, "line_right"),
    @(750, 150, "rect_center"),
    @(150, 750, "ellipse_center")
)
foreach ($p in $points) {
    $x = $p[0]; $y = $p[1]; $label = $p[2]
    $color = $img.GetPixel($x, $y)
    Write-Host ("{0,-18} ({1},{2}) = #{3:X2}{4:X2}{5:X2}" -f $label, $x, $y, $color.R, $color.G, $color.B)
}
$img.Dispose()

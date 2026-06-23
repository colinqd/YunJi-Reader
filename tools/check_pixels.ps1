Add-Type -AssemblyName System.Drawing
$img = [System.Drawing.Bitmap]::FromFile('d:\MyProg\Read\assets\app_icon_source.png')

$points = @(
    @(50, 50, "left_top_corner"),
    @(512, 512, "center"),
    @(42, 512, "circle_left_edge"),
    @(982, 512, "circle_right_edge"),
    @(262, 552, "book_left_edge"),
    @(442, 552, "book_center"),
    @(622, 552, "book_right_edge"),
    @(732, 512, "stem_start_x"),
    @(942, 512, "leaf_area")
)
foreach ($p in $points) {
    $x = $p[0]; $y = $p[1]; $label = $p[2]
    $color = $img.GetPixel($x, $y)
    Write-Host ("{0,-22} ({1},{2}) = #{3:X2}{4:X2}{5:X2}" -f $label, $x, $y, $color.R, $color.G, $color.B)
}
$img.Dispose()

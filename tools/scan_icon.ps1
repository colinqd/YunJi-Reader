Add-Type -AssemblyName System.Drawing
$img = [System.Drawing.Bitmap]::FromFile('d:\MyProg\Read\assets\app_icon_source.png')

Write-Host "Sample 16x16 grid (1 sample per 64px):"
for ($y = 32; $y -lt 1024; $y += 64) {
    $line = "y={0:D4} | " -f $y
    for ($x = 32; $x -lt 1024; $x += 64) {
        $c = $img.GetPixel($x, $y)
        if ($c.R -gt 240 -and $c.G -gt 240 -and $c.B -gt 240) {
            $line += " . "
        } elseif ($c.B -gt 100) {
            $line += " # "
        } else {
            $line += " ? "
        }
    }
    Write-Host $line
}
$img.Dispose()

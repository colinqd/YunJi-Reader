Add-Type -AssemblyName System.Drawing
$src = 'd:\MyProg\Read\assets\app_icon_source.png'
$dir = 'd:\MyProg\Read\assets\tmp'
if (-not (Test-Path $dir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
}
$img = [System.Drawing.Bitmap]::FromFile($src)

function Save-Crop([int]$x, [int]$y, [int]$w, [int]$h, [string]$name) {
    $bmp = New-Object System.Drawing.Bitmap 256, 256
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.DrawImage($img, 0, 0, [System.Drawing.Rectangle]::new($x, $y, $w, $h), [System.Drawing.GraphicsUnit]::Pixel)
    $bmp.Save((Join-Path $dir $name), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    Write-Host "Saved $name"
}

Save-Crop 0   0   512 512 'q_tl.png'
Save-Crop 512 0   512 512 'q_tr.png'
Save-Crop 0   512 512 512 'q_bl.png'
Save-Crop 512 512 512 512 'q_br.png'
$img.Dispose()

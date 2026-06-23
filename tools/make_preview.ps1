Add-Type -AssemblyName System.Drawing
$src = 'd:\MyProg\Read\assets\app_icon_source.png'
$dst = 'd:\MyProg\Read\assets\app_icon_preview.png'
$img = [System.Drawing.Image]::FromFile($src)
$bmp = New-Object System.Drawing.Bitmap 256, 256
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'
$g.DrawImage($img, 0, 0, 256, 256)
$bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose(); $img.Dispose()
Write-Host "Preview saved to $dst"

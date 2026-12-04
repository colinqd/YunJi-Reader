Add-Type -AssemblyName System.Drawing
$src = 'd:\MyProg\Read\assets\app_icon_source.png'
$img = [System.Drawing.Bitmap]::FromFile($src)

# 缩到 256x256 整图
$bmp = New-Object System.Drawing.Bitmap 256, 256
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'
$g.DrawImage($img, 0, 0, 256, 256)
$out = 'd:\MyProg\Read\assets\app_icon_256.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose(); $img.Dispose()
Write-Host "Saved $out (256x256)"

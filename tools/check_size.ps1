Add-Type -AssemblyName System.Drawing
$img = [System.Drawing.Image]::FromFile('d:\MyProg\Read\assets\app_icon_source.png')
Write-Host "Size: $($img.Width)x$($img.Height)"
$img.Dispose()

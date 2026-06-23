Add-Type -AssemblyName System.Drawing
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
Write-Host "Path type: $($path.GetType().FullName)"
Write-Host "Path value: $path"
Write-Host "Is null: $($null -eq $path)"

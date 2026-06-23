Add-Type -AssemblyName System.Drawing
$ink = [System.Drawing.Color]::FromArgb(26, 79, 140)
$inkLight = [System.Drawing.Color]::FromArgb(120, 165, 205)
$white = [System.Drawing.Color]::White

$p1 = New-Object System.Drawing.Pen($ink, 14)
Write-Host "p1: $($null -eq $p1) ; type=$($p1.GetType().FullName)"
$p2 = New-Object System.Drawing.Pen($inkLight, 8)
Write-Host "p2: $($null -eq $p2)"
$p3 = New-Object System.Drawing.Pen($ink, 5)
Write-Host "p3: $($null -eq $p3)"
$p4 = New-Object System.Drawing.Pen($white, 4)
Write-Host "p4: $($null -eq $p4)"
$b1 = New-Object System.Drawing.SolidBrush($ink)
Write-Host "b1: $($null -eq $b1)"

$p1.Dispose(); $p2.Dispose(); $p3.Dispose(); $p4.Dispose(); $b1.Dispose()

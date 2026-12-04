# SDK installation is no longer performed by the repository scripts.
[Console]::Error.WriteLine("Automatic SDK installation has been retired. See $(Join-Path $PSScriptRoot 'BUILD_INSTRUCTIONS.md') for the supported SDK and installation instructions.")
exit 1

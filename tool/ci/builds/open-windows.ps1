# Starts a built Windows app and looks at it twenty seconds later, as the Windows release is tried: still up, with a
# window.
#
#     pwsh tool/ci/builds/open-windows.ps1 <folder>\uplink_admin.exe
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
$p = Start-Process -FilePath $Exe -PassThru
Start-Sleep -Seconds 20
$p.Refresh()
if ($p.HasExited) { throw "it closed by itself (exit $($p.ExitCode))" }
if ($p.MainWindowHandle -eq 0) { throw 'it is running with no window' }
Write-Host "running, window '$($p.MainWindowTitle)'"
Stop-Process -Id $p.Id

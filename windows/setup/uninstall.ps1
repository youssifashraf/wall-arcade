# Removes Wall Arcade. Only what was installed: films in vision\recordings are the user's own.
$at = $PSScriptRoot
if (-not (Test-Path -LiteralPath "$at\WallArcade.exe")) { exit 1 }
Add-Type -AssemblyName System.Windows.Forms
if ([System.Windows.Forms.MessageBox]::Show('Remove Wall Arcade?', 'Wall Arcade', 'YesNo') -ne 'Yes') { exit 0 }
if (Get-Process -Name WallArcade -ErrorAction SilentlyContinue) {
    [void][System.Windows.Forms.MessageBox]::Show('Wall Arcade is open. Close it first.', 'Wall Arcade')
    exit 1
}
Set-Location $env:TEMP
foreach ($name in 'WallArcade.exe', 'WallArcade.pck', 'icon.ico', 'vision\python', 'vision\wallvision', 'vision\models',
                  'vision\__pycache__', 'vision\serve.py', 'vision\list_cameras.py', 'iriun',
                  'iriun.ps1', 'register.ps1', 'uninstall.ps1') {
    Remove-Item -LiteralPath "$at\$name" -Recurse -Force -ErrorAction SilentlyContinue
}
# These folders go only when nothing is left in them.
foreach ($folder in "$at\vision", $at) {
    if ((Test-Path -LiteralPath $folder) -and -not (Get-ChildItem -LiteralPath $folder -Force)) { Remove-Item -LiteralPath $folder }
}
foreach ($place in 'Programs', 'Desktop') {
    Remove-Item -LiteralPath ([Environment]::GetFolderPath($place) + '\Wall Arcade.lnk') -ErrorAction SilentlyContinue
}
Remove-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\WallArcade' -Recurse -ErrorAction SilentlyContinue
[void][System.Windows.Forms.MessageBox]::Show('Wall Arcade was removed.', 'Wall Arcade')

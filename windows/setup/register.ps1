# Run by the setup program: the start menu, the desktop, and Windows' list of installed programs.
param([string]$Version, [string]$Maker, [string]$Desktop)
$ErrorActionPreference = 'Stop'
$at = $PSScriptRoot
$shell = New-Object -ComObject WScript.Shell
$places = @('Programs')
if ($Desktop -eq 'yes') { $places += 'Desktop' }
foreach ($place in $places) {
    $link = $shell.CreateShortcut([Environment]::GetFolderPath($place) + '\Wall Arcade.lnk')
    $link.TargetPath = "$at\WallArcade.exe"
    $link.WorkingDirectory = $at
    $link.IconLocation = "$at\icon.ico"
    $link.Save()
}
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\WallArcade'
New-Item -Force -Path $key | Out-Null
$values = @{
    DisplayName     = 'Wall Arcade'
    Publisher       = $Maker
    DisplayVersion  = $Version
    DisplayIcon     = "$at\icon.ico"
    InstallLocation = $at
    UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$at\uninstall.ps1`""
}
foreach ($name in $values.Keys) { Set-ItemProperty -Path $key -Name $name -Value $values[$name] }

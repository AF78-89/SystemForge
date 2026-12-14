#requires -Version 5.1
$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot 'dist\SystemForge.exe'
if(!(Test-Path -LiteralPath $source)){throw 'Build or download SystemForge.exe first.'}
$dest=Join-Path $env:LOCALAPPDATA 'Programs\SystemForge'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
$exe=Join-Path $dest 'SystemForge.exe'
Copy-Item -LiteralPath $source -Destination $exe -Force
$shell=New-Object -ComObject WScript.Shell
$link=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'SystemForge.lnk'))
$link.TargetPath=$exe
$link.IconLocation="$exe,0"
$link.WorkingDirectory=$dest
$link.Save()
Write-Host "SystemForge installed: $exe"

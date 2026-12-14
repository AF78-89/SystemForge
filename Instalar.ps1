#requires -Version 5.1
$ErrorActionPreference='Stop'
$dest=Join-Path $env:LOCALAPPDATA 'Programs\SystemForge'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
foreach($file in 'SystemForge.ps1','Engine.ps1','Main.xaml','Theme.xaml','Updater.ps1','Iniciar.cmd','README.txt') {Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $dest -Force}
$shell=New-Object -ComObject WScript.Shell
$link=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'SystemForge.lnk'))
$link.TargetPath=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$link.Arguments='-NoProfile -ExecutionPolicy Bypass -STA -File "'+(Join-Path $dest 'SystemForge.ps1')+'"'
$link.WorkingDirectory=$dest;$link.Save()
Write-Host "SystemForge instalado em $dest"

#requires -Version 5.1
$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot 'dist\SystemForge.exe'
if(!(Test-Path -LiteralPath $source)){ $source=Join-Path $PSScriptRoot 'SystemForge.exe' }
if(!(Test-Path -LiteralPath $source)){throw 'SystemForge.exe not found.'}
$dest=Join-Path $env:LOCALAPPDATA 'Programs\SystemForge'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
$exe=Join-Path $dest 'SystemForge.exe'
if(Test-Path -LiteralPath $exe){Copy-Item -LiteralPath $exe -Destination ($exe+'.previous') -Force}
Copy-Item -LiteralPath $source -Destination $exe -Force
$shell=New-Object -ComObject WScript.Shell
foreach($folder in @([Environment]::GetFolderPath('Desktop'),[Environment]::GetFolderPath('Programs'))){
 $link=$shell.CreateShortcut((Join-Path $folder 'SystemForge.lnk'));$link.TargetPath=$exe;$link.IconLocation="$exe,0";$link.WorkingDirectory=$dest;$link.Save()
}
Write-Host "SystemForge installed: $exe" -ForegroundColor Green
Start-Process -FilePath $exe

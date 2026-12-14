#requires -Version 5.1
param([Parameter(Mandatory=$true)][string]$Version,[string]$Message='Update SystemForge')
$ErrorActionPreference='Stop'
if($Version -notmatch '^\d+\.\d+\.\d+$'){throw 'Use x.y.z'}
$gitExe=(Get-Command git.exe -ErrorAction Stop).Source
function Invoke-GitChecked { & $gitExe @args; if($LASTEXITCODE -ne 0){throw "Git failed: $args"} }
Push-Location $PSScriptRoot
try {
 $tag="v$Version"
 $existing=Invoke-GitChecked ls-remote --tags origin "refs/tags/$tag"
 if($existing){throw "Remote tag already exists: $tag"}
 Set-Content VERSION $Version -Encoding ASCII
 Invoke-GitChecked add -- VERSION SystemForge.ps1 Engine.ps1 Main.xaml Theme.xaml Updater.ps1 Build.ps1 Publish.ps1 launcher/main.go launcher/icon_windows_amd64.syso SystemForge.ico SystemForge.png .github README.md .gitignore Iniciar.cmd Instalar.ps1 Instalar.cmd
 & $gitExe diff --cached --quiet
 if($LASTEXITCODE -eq 1){Invoke-GitChecked commit -m $Message}elseif($LASTEXITCODE -ne 0){throw 'git diff failed'}
 Invoke-GitChecked push origin HEAD:main
 Invoke-GitChecked tag $tag
 Invoke-GitChecked push origin $tag
}finally{Pop-Location}

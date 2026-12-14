#requires -Version 5.1
param([Parameter(Mandatory=$true)][string]$Version,[string]$Message='Update SystemForge')
$ErrorActionPreference='Stop'
if($Version -notmatch '^\d+\.\d+\.\d+$'){throw 'Use x.y.z'}
function Invoke-SFGit { & git.exe @args; if($LASTEXITCODE){throw 'Git command failed'} }
Push-Location $PSScriptRoot
try {
 Invoke-SFGit remote get-url origin
 Set-Content VERSION $Version -Encoding ASCII
 Invoke-SFGit add -- VERSION SystemForge.ps1 Engine.ps1 Main.xaml Theme.xaml Updater.ps1 Build.ps1 Publish.ps1 launcher/main.go .github README.md .gitignore Iniciar.cmd Instalar.ps1
 & git.exe diff --cached --quiet
 if($LASTEXITCODE -eq 1){Git commit -m $Message}elseif($LASTEXITCODE -ne 0){throw 'git diff failed'}
 Invoke-SFGit tag "v$Version"
 Invoke-SFGit push origin HEAD
 Invoke-SFGit push origin "v$Version"
}finally{Pop-Location}

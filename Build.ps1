#requires -Version 5.1
param([string]$Repository='', [string]$Version=(Get-Content "$PSScriptRoot\VERSION" -Raw).Trim())
$ErrorActionPreference='Stop'
if($Version -notmatch '^\d+\.\d+\.\d+$'){throw 'Invalid version'}
if($Repository -and $Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'){throw 'Use owner/repo'}
Push-Location $PSScriptRoot
try {
 New-Item -ItemType Directory -Force launcher/payload,dist | Out-Null
 Copy-Item SystemForge.ps1,Engine.ps1,Main.xaml,Theme.xaml,Updater.ps1,SystemForge.ico,SystemForge.png -Destination launcher/payload -Force
 $env:GO111MODULE='off'
 $env:GOOS='windows';$env:GOARCH='amd64';$env:CGO_ENABLED='0'
 go build -trimpath -ldflags "-s -w -H windowsgui -X main.version=$Version -X main.repo=$Repository" -o dist/SystemForge.exe ./launcher
 if($LASTEXITCODE){throw 'Build failed'}
 $hash=(Get-FileHash dist/SystemForge.exe -Algorithm SHA256).Hash.ToLowerInvariant()
 Set-Content dist/SystemForge.exe.sha256 -Value "$hash  SystemForge.exe" -Encoding ASCII
}finally{Pop-Location}

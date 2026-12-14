param([string]$Mode='Check',[string]$Target,[string]$ExpectedHash,[string]$Download,[int]$LauncherPid)
$ErrorActionPreference='Stop'
if($Mode -eq 'Apply'){
 try{
  if($LauncherPid){Wait-Process -Id $LauncherPid -Timeout 120 -ErrorAction SilentlyContinue; if(Get-Process -Id $LauncherPid -ErrorAction SilentlyContinue){throw 'App still running'}}
  if((Get-FileHash -LiteralPath $Download -Algorithm SHA256).Hash -ne $ExpectedHash){throw 'Hash mismatch'}
  $backup=$Target+'.previous'; [IO.File]::Replace($Download,$Target,$backup,$true)
  Start-Process -FilePath $Target
 }catch{Add-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'SystemForge\activity.log') -Value "Update failed: $_"; [void][Reflection.Assembly]::LoadWithPartialName('PresentationFramework');[void][Windows.MessageBox]::Show("Update failed: $_",'SystemForge')}
 return
}
if($env:SF_REPO -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' -or !$env:SF_EXE){throw 'Build with a GitHub repository to enable updates.'}
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$releases=Invoke-RestMethod -Uri "https://api.github.com/repos/$env:SF_REPO/releases?per_page=30" -Headers @{'User-Agent'='SystemForge'} -TimeoutSec 20
$release=$releases | Where-Object {!$_.draft -and $_.tag_name -match '^v\d+\.\d+\.\d+$'} | Sort-Object {[version]$_.tag_name.Substring(1)} -Descending | Select-Object -First 1
if(!$release){return}
if($release.tag_name -notmatch '^v(\d+\.\d+\.\d+)$'){throw 'Invalid release version'}
$v=[version]$Matches[1];if($v -le [version]$env:SF_VERSION){return}
$prefix="https://github.com/$env:SF_REPO/releases/download/$($release.tag_name)/"
foreach($name in 'SystemForge.exe','SystemForge.exe.sha256'){ $a=@($release.assets | Where-Object name -eq $name);if($a.Count -ne 1 -or $a[0].browser_download_url -ne ($prefix+$name)){throw 'Missing or invalid asset'}}
$hashFile=[IO.Path]::GetTempFileName();try{Invoke-WebRequest -UseBasicParsing -Uri ($prefix+'SystemForge.exe.sha256') -OutFile $hashFile -TimeoutSec 20;$hashText=[IO.File]::ReadAllText($hashFile)}finally{Remove-Item -LiteralPath $hashFile -ErrorAction SilentlyContinue}
if($hashText -notmatch '^([a-fA-F0-9]{64})\s'){throw 'Invalid checksum'};$hash=$Matches[1]
[pscustomobject]@{Name='SystemForge';Detail="GitHub release $v";Value='Update available';Version="$v";Url=($prefix+'SystemForge.exe');Hash=$hash}

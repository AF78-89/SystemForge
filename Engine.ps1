param([string]$Operation,$Payload)
$ErrorActionPreference='Stop'
function Row($name,$detail,$value){[pscustomobject]@{Name=[string]$name;Detail=[string]$detail;Value=[string]$value}}
function Size($n){'{0:N2} MB' -f ($n/1MB)}
function Roots { if($script:cachedRoots){return $script:cachedRoots}; $script:cachedRoots=@(@((Join-Path $env:LOCALAPPDATA 'Temp'),(Join-Path $env:LOCALAPPDATA 'D3DSCache'),(Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache'),(Join-Path $env:LOCALAPPDATA 'AMD\DxCache'),(Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\Default\Cache'),(Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data\Default\Cache')) | Where-Object {$_ -and (Test-Path -LiteralPath $_)} | ForEach-Object {[IO.Path]::GetFullPath($_).TrimEnd('\')} | Select-Object -Unique); $script:cachedRoots }
function Safe-File($path){
    $p=[IO.Path]::GetFullPath($path); $valid=$false
    foreach($r in (Roots)){if($p.StartsWith($r+'\',[StringComparison]::OrdinalIgnoreCase)){$valid=$true;break}}
    if(!$valid -or (CleanerExcluded $p)){return $false}; $f=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    if(!$f -or $f.PSIsContainer -or $f.LastWriteTime -gt (Get-Date).AddDays(-7)){return $false}
    $cur=$f; while($cur){if($cur.Attributes -band [IO.FileAttributes]::ReparsePoint){return $false}; if($cur -is [IO.FileInfo]){$cur=$cur.Directory}else{$cur=$cur.Parent}}
    return $true
}
function TempFiles { $seen=@{}; foreach($r in (Roots)){ $queue=[Collections.Generic.Queue[string]]::new(); $queue.Enqueue($r); while($queue.Count){$dir=$queue.Dequeue(); foreach($f in (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)){if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}; if($f.PSIsContainer){$queue.Enqueue($f.FullName)}elseif(!$seen.ContainsKey($f.FullName) -and (Safe-File $f.FullName)){$seen[$f.FullName]=$true; $f}}}} }
function Programs {foreach($base in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'){foreach($p in (Get-ItemProperty "$base\*" -ErrorAction SilentlyContinue)){if($p.DisplayName -and !$p.SystemComponent -and !$p.ParentKeyName){[pscustomobject]@{Name=$p.DisplayName;Detail="$($p.Publisher) | $($p.DisplayVersion)";Value=if($p.EstimatedSize){Size ($p.EstimatedSize*1KB)}else{'Desconhecido'};Key=$p.PSPath;CanUninstall=([bool]$p.UninstallString -and $p.NoRemove -ne 1)}}}}}
function Native($exe,$arguments){$lines=& $exe @arguments 2>&1; $code=$LASTEXITCODE; foreach($line in $lines){Row $exe ([string]$line) "Exit $code"}; if($code -ne 0){throw "$exe terminou com codigo $code"}}
function Overview { $os=Get-CimInstance Win32_OperatingSystem; $cpu=Get-CimInstance Win32_Processor; Row 'Windows' $os.Caption $os.Version; foreach($c in $cpu){Row 'CPU' $c.Name "$($c.LoadPercentage)%"}; Row 'RAM' "Total: $(Size ($os.TotalVisibleMemorySize*1KB))" (Size (($os.TotalVisibleMemorySize-$os.FreePhysicalMemory)*1KB)); Get-CimInstance Win32_VideoController | ForEach-Object {Row 'GPU' $_.Name $_.DriverVersion}; foreach($d in (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')){Row $d.DeviceID "Livre: $(Size $d.FreeSpace)" (Size $d.Size)} }
function Walk-UserFiles($rootPath) {
    $rootItem=Get-Item -LiteralPath $rootPath -ErrorAction Stop
    if(!$rootItem.PSIsContainer -or ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Escolhe uma pasta normal.'}
    $q=[Collections.Generic.Queue[string]]::new(); $q.Enqueue($rootItem.FullName)
    while($q.Count){foreach($f in (Get-ChildItem -LiteralPath ($q.Dequeue()) -Force -ErrorAction SilentlyContinue)){if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){continue};if($f.PSIsContainer){$q.Enqueue($f.FullName)}else{$f}}}
}
function DriverUpdates {
    $session=New-Object -ComObject Microsoft.Update.Session
    $searcher=$session.CreateUpdateSearcher(); $result=$searcher.Search("IsInstalled=0 and IsHidden=0 and Type='Driver'")
    foreach($u in $result.Updates){[pscustomobject]@{Name=$u.Title;Detail="$($u.DriverManufacturer) | $($u.DriverModel)";Value='Disponivel';UpdateId=$u.Identity.UpdateID;Revision=$u.Identity.RevisionNumber}}
}
function LocalData { Join-Path $env:LOCALAPPDATA 'SystemForge' }
function Quarantine($items){
    Add-Type -AssemblyName Microsoft.VisualBasic
    foreach($r in $items){try{if(!(Safe-File $r.Path)){throw 'Fora dos criterios de seguranca'}; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($r.Path,[Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,[Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin);Row $r.Name $r.Path 'Enviado para reciclagem'}catch{Row $r.Name $_.Exception.Message 'Ignorado'}}
}
function Require-EngineAdmin {
 if(!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator required'}
}
function StartupEntries {
 foreach($key in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce')){
  if(!(Test-Path -LiteralPath $key)){continue}; $k=Get-Item -LiteralPath $key
  foreach($n in $k.GetValueNames()){if(!$n){continue};[pscustomobject]@{Name=$n;Detail=[string]$k.GetValue($n,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames);Value='Enabled (current user)';StartupKey=$key;StartupName=$n}}
 }
}
function StartupBackupPath { Join-Path (LocalData) 'startup-backups' }
function StartupDisable($r){
 $allowed=@('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce')
 if($r.StartupKey -notin $allowed -or !$r.StartupName){throw 'Select a current-user startup entry'}
 $k=Get-Item -LiteralPath $r.StartupKey; $n=[string]$r.StartupName
 if($n -notin $k.GetValueNames()){throw 'Entry no longer exists'}
 $kind=$k.GetValueKind($n);if($kind -notin @('String','ExpandString')){throw 'Unsupported registry value'}
 $v=$k.GetValue($n,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
 if($v -cne $r.Detail){throw 'Entry changed; refresh the list'}
 $dir=StartupBackupPath;New-Item -ItemType Directory -Path $dir -Force|Out-Null
 $file=Join-Path $dir ([guid]::NewGuid().ToString()+'.json')
 [pscustomobject]@{Key=$r.StartupKey;Name=$n;Data=$v;Kind=[string]$kind}|ConvertTo-Json|Set-Content -LiteralPath $file -Encoding UTF8
 Remove-ItemProperty -LiteralPath $r.StartupKey -Name $n
 Row $n $file 'Disabled; backup saved'
}
function StartupRestore($r){
 $dir=StartupBackupPath;$file=[IO.Path]::GetFullPath([string]$r.BackupPath)
 if([IO.Path]::GetDirectoryName($file) -ne $dir -or [IO.Path]::GetFileName($file) -notmatch '^[a-f0-9-]{36}\.json$'){throw 'Invalid backup'}
 $b=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
 if($b.Key -notin @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce') -or !$b.Name -or $b.Kind -notin @('String','ExpandString')){throw 'Invalid backup data'}
 if(!(Test-Path -LiteralPath $b.Key)){New-Item -Path $b.Key -Force|Out-Null};$k=Get-Item -LiteralPath $b.Key
 if($b.Name -in $k.GetValueNames()){throw 'Existing entry will not be overwritten'}
 New-ItemProperty -LiteralPath $b.Key -Name $b.Name -Value ([string]$b.Data) -PropertyType $b.Kind|Out-Null
 Row $b.Name $b.Key 'Restored'
}
function DriverInstall($r){
 Require-EngineAdmin
 if($r.UpdateId -notmatch '^[a-fA-F0-9-]{36}$'){throw 'Select an official driver update first'}
 $session=New-Object -ComObject Microsoft.Update.Session
 $result=$session.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Driver' and UpdateID='$($r.UpdateId)'")
 $u=@($result.Updates|Where-Object {$_.Identity.RevisionNumber -eq $r.Revision})
 if($u.Count -ne 1){throw 'Driver update changed; rescan'}
 if(!$u[0].EulaAccepted){throw 'Driver requires license acceptance. Use Windows Update.'}
 if($u[0].InstallationBehavior.CanRequestUserInput){throw 'Interactive driver: use Windows Update'}
 $dest=Join-Path (LocalData) ('Drivers-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $dest|Out-Null
 & pnputil.exe /export-driver '*' $dest | Out-Null
 if($LASTEXITCODE -ne 0){throw 'Driver backup failed; installation cancelled'}
 Checkpoint-Computer -Description 'SystemForge driver update' -RestorePointType MODIFY_SETTINGS
 $col=New-Object -ComObject Microsoft.Update.UpdateColl;[void]$col.Add($u[0]);$down=$session.CreateUpdateDownloader();$down.Updates=$col;$dr=$down.Download()
 if($dr.ResultCode -ne 2){throw "Driver download failed: $($dr.ResultCode)"}
 $installer=$session.CreateUpdateInstaller();$installer.Updates=$col;$result=$installer.Install()
 Row $u[0].Title "Backup: $dest | Reboot required: $($result.RebootRequired)" "Windows Update result: $($result.ResultCode)"
 if($result.ResultCode -ne 2){throw "Driver installation result: $($result.ResultCode)"}
}

function ResidualCandidates($name){
 if(!$name -or $name.Length -lt 4 -or $name -match '[\\/:*?"<>|]' -or $name -in @('Microsoft','Windows','Packages','Programs','Temp','SystemForge','Common Files')){return}
 foreach($base in @($env:LOCALAPPDATA,$env:APPDATA)){
  $path=Join-Path $base $name
  if(Test-Path -LiteralPath $path -PathType Container){
   $item=Get-Item -LiteralPath $path -Force
   if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
   Row 'Possible app data' $item.FullName 'Review manually; may contain personal data'
  }
 }
 foreach($key in @("HKCU:\Software\$name")){
  if(Test-Path -LiteralPath $key){Row 'Possible registry residue' $key 'Review only; not deleted'}
 }
}
function UninstallHistoryFile {Join-Path (LocalData) 'uninstall-history.jsonl'}
function RecordUninstall($name,$key,$code){
 [pscustomobject]@{Name=$name;Key=$key;ExitCode=$code;Date=(Get-Date -Format s)}|ConvertTo-Json -Compress|Add-Content -LiteralPath (UninstallHistoryFile) -Encoding UTF8
}
function ResidualHistory {
 $file=UninstallHistoryFile
 if(!(Test-Path -LiteralPath $file)){return}
 $installed=@(Programs)
 foreach($line in (Get-Content -LiteralPath $file -Tail 200)){
  try{$r=$line|ConvertFrom-Json}catch{continue}
  if($r.ExitCode -ne 0 -or @($installed|Where-Object {$_.Name -eq $r.Name}).Count){continue}
  ResidualCandidates $r.Name
 }
}
function CleanerExclusionsFile {Join-Path (LocalData) 'cleaner-exclusions.txt'}
function CleanerExcluded($path){
 $file=CleanerExclusionsFile
 $lines=if($Operation -in @('Cleaner','CleanerSummary','SmartScan')){if(!$script:exclusionsLoaded){$script:exclusionsLoaded=$true;$script:exclusions=@(if(Test-Path -LiteralPath $file){Get-Content -LiteralPath $file})};$script:exclusions}else{if(Test-Path -LiteralPath $file){Get-Content -LiteralPath $file}}
 foreach($line in $lines){if($line -and ($path -ieq $line -or $path.StartsWith($line.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase))){return $true}}
 return $false
}

function Invoke-VerifiedUninstall($item) {
 $name=[string]$item.Name; $key=[string]$item.Key
 if($key -notmatch '^Microsoft\.PowerShell\.Core\\Registry::HKEY_(LOCAL_MACHINE|CURRENT_USER)\\SOFTWARE\\(WOW6432Node\\)?Microsoft\\Windows\\CurrentVersion\\Uninstall\\[^\\]+$'){throw 'Entrada de desinstalacao invalida.'}
 $p=Get-ItemProperty -LiteralPath $key -ErrorAction Stop
 if($p.DisplayName -ne $name -or !$p.UninstallString -or $p.NoRemove -eq 1){throw 'Desinstalador indisponivel ou protegido. Usa as Definicoes do Windows.'}
 # Never run user-controlled registry commands elevated by this application.
 if(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Abre o SystemForge normalmente (sem administrador). O desinstalador oficial pedira UAC se necessario.'}
 $cmd=[Environment]::ExpandEnvironmentVariables([string]$p.UninstallString).Trim()
 if($cmd -match '^"([^"]+)"\s*(.*)$'){$exe=$Matches[1];$arguments=$Matches[2]}
 elseif($cmd -match '^(.+?\.exe)(?:\s+|$)(.*)$'){$exe=$Matches[1];$arguments=$Matches[2]}
 else{throw 'Formato nao suportado. Usa Aplicacoes Windows.'}
 if([IO.Path]::GetFileName($exe) -ieq 'msiexec.exe'){
  $exe=Join-Path $env:SystemRoot 'System32\msiexec.exe'
  if($arguments -match '(?i)^\s*/[IX]\s*(\{[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\})(?:\s|$)'){$arguments='/x '+$Matches[1]}
  else{throw 'Comando MSI nao reconhecido. Usa Aplicacoes Windows.'}
 }
 if(![IO.Path]::IsPathRooted($exe) -or !(Test-Path -LiteralPath $exe -PathType Leaf)){throw 'Executavel do fornecedor nao localizado. Usa Aplicacoes Windows.'}
 if([IO.Path]::GetFileName($exe) -in @('cmd.exe','powershell.exe','pwsh.exe','wscript.exe','cscript.exe','rundll32.exe','mshta.exe','regsvr32.exe')){throw 'Desinstalador indireto: usa Aplicacoes Windows.'}
 $sp=@{FilePath=$exe;PassThru=$true;WindowStyle='Normal';ErrorAction='Stop'};if($arguments){$sp.ArgumentList=$arguments}
 Write-Information "A abrir o desinstalador oficial de $name. Confirma a janela do fornecedor e o UAC, se aparecer." -InformationAction Continue
 $sp.Wait=$true
 Write-Information 'A aguardar a conclusao do desinstalador oficial. Conclui os passos na janela do fornecedor.' -InformationAction Continue
 $proc=Start-Process @sp
 $code=$proc.ExitCode
 Write-Information "Processo terminou (codigo $code). A verificar o registo de programas..." -InformationAction Continue
 $present=$true
 for($i=0;$i -lt 15;$i++){
  $present=Test-Path -LiteralPath $key -ErrorAction Stop
  if(!$present){break}; Start-Sleep -Seconds 1
 }
 $state=if($code -eq 1602 -or $code -eq 1223){'Cancelado'}elseif($code -in @(1641,3010)){'Reinicio necessario'}elseif($code -eq 0 -and !$present){'Remocao confirmada no inventario'}elseif($code -eq 0){'Ainda listado - nao confirmado'}else{'Falhou ou terminou com aviso'}
 RecordUninstall $name $key $code
 [pscustomobject]@{Name=$name;Detail="Codigo de saida: $code | Entrada ainda presente: $present";Value=$state;ExitCode=$code;StillInstalled=$present;Key=$key}
}

switch($Operation){
 'ResidualHistory' {ResidualHistory}
 'CleanerExclude' {foreach($r in $Payload){if(!$r.Path -or !(Safe-File $r.Path)){continue};Add-Content -LiteralPath (CleanerExclusionsFile) -Value $r.Path -Encoding UTF8;Row $r.Name $r.Path 'Excluded'}}
 'CleanerExclusions' {if(Test-Path -LiteralPath (CleanerExclusionsFile)){Get-Content -LiteralPath (CleanerExclusionsFile)|Sort-Object -Unique|ForEach-Object {Row 'Excluded' $_ 'Protected'}}}
 'CleanerResetExclusions' {if(Test-Path -LiteralPath (CleanerExclusionsFile)){Remove-Item -LiteralPath (CleanerExclusionsFile)};Row 'Exclusions' 'List cleared' 'OK'}

 'StartupManage' {StartupEntries}
 'StartupDisable' {StartupDisable $Payload}
 'StartupBackups' {$dir=StartupBackupPath;if(Test-Path -LiteralPath $dir){Get-ChildItem -LiteralPath $dir -Filter '*.json' -File|ForEach-Object {try{$b=Get-Content -LiteralPath $_.FullName -Raw|ConvertFrom-Json;[pscustomobject]@{Name=$b.Name;Detail=$b.Data;Value='Backup';BackupPath=$_.FullName}}catch{}}}}
 'StartupRestore' {StartupRestore $Payload}
 'DriverInstall' {DriverInstall $Payload}
 'DriverBackups' {Get-ChildItem -LiteralPath (LocalData) -Directory -Filter 'Drivers-*' -ErrorAction SilentlyContinue | Where-Object {!($_.Attributes -band [IO.FileAttributes]::ReparsePoint)} | ForEach-Object {[pscustomobject]@{Name=$_.Name;Detail=$_.FullName;Value=$_.CreationTime.ToString('g');DriverBackupPath=$_.FullName}}}
 'DriverRestore' {
  Require-EngineAdmin
  $dir=Get-Item -LiteralPath $Payload.DriverBackupPath -ErrorAction Stop
  if(!$dir.PSIsContainer -or $dir.Parent.FullName -ne (LocalData) -or $dir.Name -notmatch '^Drivers-[a-zA-Z0-9-]+$' -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Invalid backup directory'}
  $files=@(Walk-UserFiles $dir.FullName | Where-Object Extension -eq '.inf');if(!$files.Count){throw 'No INF files in backup'}
  Checkpoint-Computer -Description 'SystemForge driver restore' -RestorePointType MODIFY_SETTINGS
  foreach($f in $files){Write-Information "Restoring $($f.Name)" -InformationAction Continue;Native 'pnputil.exe' @('/add-driver',$f.FullName,'/install')}
 }
 'GPUUsage' {try{$gpu=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction Stop; $gpu|Where-Object {$_.UtilizationPercentage -gt 0}|Sort-Object UtilizationPercentage -Descending|Select-Object -First 30|ForEach-Object {Row 'GPU engine' $_.Name "$($_.UtilizationPercentage)%"}}catch{Row 'GPU' 'Performance counters unavailable' 'Unsupported'}}
 'Thermal' {try{Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop|ForEach-Object {Row 'ACPI thermal zone' $_.InstanceName ('{0:N1} C' -f ($_.CurrentTemperature/10-273.15))}}catch{Row 'Temperature' 'ACPI sensors unavailable; not a CPU/GPU temperature reading' 'Unsupported'}}
 'RepairSFC' {Require-EngineAdmin;Native 'sfc.exe' @('/scannow')}
 'RepairDISM' {Require-EngineAdmin;Native 'dism.exe' @('/Online','/Cleanup-Image','/RestoreHealth')}

 'CleanerSummary' { $files=@(TempFiles);foreach($r in (Roots)){$m=$files | Where-Object {$_.FullName.StartsWith($r+'\',[StringComparison]::OrdinalIgnoreCase)} | Measure-Object Length -Sum;Row ([IO.Path]::GetFileName($r)) $r ("$($m.Count) ficheiros | $(Size $m.Sum)")}}
 'ProblemDevices' {Get-CimInstance Win32_PnPEntity | Where-Object {$_.ConfigManagerErrorCode -ne 0 -and $null -ne $_.ConfigManagerErrorCode} | ForEach-Object {Row $_.Name $_.PNPDeviceID ("Windows error $($_.ConfigManagerErrorCode)")}}
 'MemoryConsumers' {Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 30 | ForEach-Object {Row $_.ProcessName ("PID $($_.Id) | private $(Size $_.PrivateMemorySize64)") (Size $_.WorkingSet64)}}

 'AppUpdate' { & (Join-Path $PSScriptRoot 'Updater.ps1') }
 'AppDownload' {
  $u=$Payload; if($u.Url -notmatch '^https://github\.com/' -or $u.Hash -notmatch '^[a-fA-F0-9]{64}$'){throw 'Invalid update'}
  $file=Join-Path ([IO.Path]::GetDirectoryName($env:SF_EXE)) ('SystemForge-'+[guid]::NewGuid().ToString()+'.download')
  try{Invoke-WebRequest -UseBasicParsing -Uri $u.Url -OutFile $file -TimeoutSec 120;if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $u.Hash){throw 'Checksum mismatch'};[pscustomobject]@{Name='Update';Detail=$file;Value='Verified SHA256';Path=$file;Hash=$u.Hash}}catch{Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue;throw}
 }
 'Hardware' {Get-CimInstance Win32_VideoController | ForEach-Object {Row $_.Name $_.DriverVersion $_.VideoProcessor};Get-CimInstance Win32_PhysicalMemory | ForEach-Object {Row $_.DeviceLocator "$($_.Manufacturer) | $($_.Speed) MHz" (Size $_.Capacity)};Get-CimInstance Win32_BaseBoard | ForEach-Object {Row 'Motherboard' $_.Manufacturer $_.Product}}
 'DiskHealth' {Get-PhysicalDisk | ForEach-Object {Row $_.FriendlyName "$($_.MediaType) | $($_.OperationalStatus)" $_.HealthStatus}}
 'ResidualReview' {$p=Get-ItemProperty -LiteralPath $Payload.Key;if($p.DisplayName -ne $Payload.Name){throw 'Program changed'};if($p.InstallLocation){Row 'Install location' $p.InstallLocation 'Review only - not safe to delete automatically'};Row 'Registry entry' $p.PSPath 'Review only';ResidualCandidates $p.DisplayName;if(!$p.InstallLocation){Row 'Install location' 'Not provided by publisher' 'Unknown'}}

 'Overview' {Overview}
'LargeFiles' {Walk-UserFiles $Payload | Where-Object Length -ge 100MB | Sort-Object Length -Descending | Select-Object -First 500 | ForEach-Object {Row $_.Name $_.FullName (Size $_.Length)}}
'Duplicates' { $groups=Walk-UserFiles $Payload | Where-Object Length -gt 0 | Group-Object Length | Where-Object Count -gt 1; foreach($g in $groups){$hashed=foreach($f in $g.Group){try{[pscustomobject]@{File=$f;Hash=(Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash}}catch{}}; foreach($h in ($hashed | Group-Object Hash | Where-Object Count -gt 1)){foreach($item in $h.Group){Row $item.File.Name $item.File.FullName "$(Size $item.File.Length) | $($h.Name.Substring(0,12))"}}}}
'FolderUsage' {foreach($dir in (Get-ChildItem -LiteralPath $Payload -Directory -Force -ErrorAction SilentlyContinue)){if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){continue};$m=Walk-UserFiles $dir.FullName | Measure-Object Length -Sum;Row $dir.Name "$($m.Count) ficheiros | $($dir.FullName)" (Size $m.Sum)}}
'DriverUpdates' {DriverUpdates}
'StoreApps' {Get-AppxPackage | Sort-Object Name | ForEach-Object {Row $_.Name $_.Publisher $_.Version}}
'PowerUndo' {$file=Join-Path (LocalData) 'previous-power.txt';if(!(Test-Path -LiteralPath $file)){throw 'Sem plano anterior guardado'};$id=(Get-Content -LiteralPath $file -Raw).Trim();if($id -notmatch '^[0-9a-fA-F-]{36}$'){throw 'Plano invalido'};Native 'powercfg.exe' @('/setactive',$id);Remove-Item -LiteralPath $file}
'BrowserPrivacy' {foreach($n in 'Google\Chrome','Microsoft\Edge','Mozilla\Firefox'){ $d=Join-Path $env:LOCALAPPDATA $n;Row $n $d $(if(Test-Path -LiteralPath $d){'Perfil local detetado'}else{'Nao detetado'})}}

'SmartScan' {Overview; $f=@(TempFiles); Row 'Temporarios' "$($f.Count) ficheiros elegiveis" (Size (($f|Measure-Object Length -Sum).Sum)); Row 'Programas' 'Inventario de desinstalacao' @(Programs).Count; Row 'Drivers' 'Inventario local, nao verifica atualizacoes' @(Get-CimInstance Win32_PnPSignedDriver).Count}
'Cleaner' {foreach($f in (TempFiles)){[pscustomobject]@{Name=$f.Name;Detail=$f.FullName;Value=Size $f.Length;Path=$f.FullName;Bytes=$f.Length}}}
'RecycleClean' {Quarantine $Payload}
'Clean' {foreach($r in $Payload){try{if(!(Safe-File $r.Path)){throw 'Ficheiro fora dos criterios de seguranca'}; Remove-Item -LiteralPath $r.Path -Force; Row $r.Name $r.Path 'Eliminado'}catch{Row $r.Name $_.Exception.Message 'Ignorado'}}}
'Drivers' {Get-CimInstance Win32_PnPSignedDriver | ForEach-Object {Row $_.DeviceName "$($_.Manufacturer) | $($_.DriverVersion) | $($_.InfName)" $(if($_.IsSigned){'Assinado'}else{'Nao assinado / desconhecido'})}}
'DriverBackup' {$dest=Join-Path $Payload ('Drivers-'+(Get-Date -Format yyyyMMdd-HHmmss)); New-Item -ItemType Directory -Path $dest -Force|Out-Null; Native 'pnputil.exe' @('/export-driver','*',$dest); Row 'Backup' $dest 'Concluido'}
'Programs' {Programs | Sort-Object Name}
 'Uninstall' {foreach($item in @($Payload)){try{Invoke-VerifiedUninstall $item}catch{[pscustomobject]@{Name=$item.Name;Key=$item.Key;Value='Falhou / cancelado';Detail=$_.Exception.Message;StillInstalled=$true;ExitCode=-1}}}}
'Processes' {Get-Process | Sort-Object WorkingSet64 -Descending | ForEach-Object {Row $_.ProcessName "PID $($_.Id)" (Size $_.WorkingSet64)}}
'Startup' {Get-CimInstance Win32_StartupCommand | ForEach-Object {Row $_.Name $_.Command $_.Location}}
'Services' {Get-CimInstance Win32_Service | ForEach-Object {Row $_.DisplayName "$($_.Name) | $($_.StartMode)" $_.State}}
'Power' {Native 'powercfg.exe' @('/list')}
'PowerSet' {if($Payload -notin @('SCHEME_BALANCED','SCHEME_MIN','SCHEME_MAX')){throw 'Plano invalido'};  $old=(& powercfg.exe /getactivescheme | Out-String);if($old -match '[0-9a-fA-F-]{36}' -and !(Test-Path -LiteralPath (Join-Path (LocalData) 'previous-power.txt'))) {Set-Content -LiteralPath (Join-Path (LocalData) 'previous-power.txt') -Value $Matches[0]}; Native 'powercfg.exe' @('/setactive',$Payload); Native 'powercfg.exe' @('/getactivescheme')}
'Security' {try{$m=Get-MpComputerStatus; Row 'Defender' 'Protecao em tempo real' $m.RealTimeProtectionEnabled;Row 'Defender' 'Antivirus ativo' $m.AntivirusEnabled}catch{Row 'Defender' $_.Exception.Message 'Indisponivel'}; Get-NetFirewallProfile | ForEach-Object {Row $_.Name 'Firewall' $_.Enabled}}
'Disks' {Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {Row $_.DeviceID "Livre: $(Size $_.FreeSpace)" (Size $_.Size)}}
'Network' {Get-NetIPConfiguration | ForEach-Object {Row $_.InterfaceAlias ($_.IPv4Address.IPAddress -join ', ') ($_.IPv4DefaultGateway.NextHop -join ', ')}}
'DNS' {Clear-DnsClientCache; Row 'DNS' 'Cache local limpa' 'OK'}
'SFC' {Native 'sfc.exe' @('/verifyonly')}
'DISM' {Native 'dism.exe' @('/Online','/Cleanup-Image','/ScanHealth')}
'RestoreList' {Get-ComputerRestorePoint | ForEach-Object {Row $_.Description $_.CreationTime $_.SequenceNumber}}
'RestoreCreate' {Checkpoint-Computer -Description 'SystemForge manual' -RestorePointType MODIFY_SETTINGS; Row 'Restauro' 'Pedido ao Windows concluido; verifica na lista' 'OK'}
'History' {if(Test-Path -LiteralPath $Payload){Get-Content -LiteralPath $Payload -Tail 500 | ForEach-Object {Row 'Log' $_ ''}}}
default {throw 'Operacao desconhecida'}
}

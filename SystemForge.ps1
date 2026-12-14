#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$root = $PSScriptRoot
$data = Join-Path $env:LOCALAPPDATA 'SystemForge'
New-Item -ItemType Directory -Path $data -Force | Out-Null
$log = Join-Path $data 'activity.log'
function Write-Log($message) { Add-Content -LiteralPath $log -Value "$(Get-Date -Format s) $message" -Encoding UTF8 }
[xml]$layout = Get-Content -LiteralPath (Join-Path $root 'Main.xaml') -Raw -Encoding UTF8
$window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($layout))
$theme = [Windows.Markup.XamlReader]::Parse((Get-Content -LiteralPath (Join-Path $root 'Theme.xaml') -Raw -Encoding UTF8))
# Main.xaml uses dynamic resources so the original theme can be loaded at runtime.
$window.Resources.MergedDictionaries.Add($theme)
$window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new((Join-Path $root 'SystemForge.ico')))
$window.FindName('BrandLogo').Source = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new((Join-Path $root 'SystemForge.png')))
$stableIcon=Join-Path $data 'SystemForge-0.7.0.ico'
Copy-Item -LiteralPath (Join-Path $root 'SystemForge.ico') -Destination $stableIcon -Force
foreach($n in 'Nav','TitleText','Subtitle','Actions','Results','Status','Busy','Search','Summary','Cards','Minimize','Maximize','Close','Header','CpuValue','RamValue','DiskValue','CpuBar','RamBar','DiskBar','AdminLabel','ScanLabel','CpuGraph','RamGraph','DiskGraph','ExportResults','SelectionInfo','OpenLocation','TaskPanel','TaskMessage','TaskElapsed','DialogShade','SelectionHint') { Set-Variable -Name $n -Value $window.FindName($n) -Scope Script }
$script:rows = @(); $script:updateChecked=$false; $script:job = $null; $script:page = ''; $script:after = $null
$script:admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$AdminLabel.Text=if($script:admin){'ADMINISTRADOR'}else{'UTILIZADOR NORMAL'}
$worker = Join-Path $root 'Engine.ps1'
function Show-ForgeDialog([string]$message,[string]$title='Confirmacao',[switch]$Confirm,[switch]$Danger) {
    $dialog=[Windows.Window]::new(); $dialog.Owner=$window; $dialog.WindowStartupLocation='CenterOwner'; $dialog.WindowStyle='None'; $dialog.ResizeMode='NoResize'; $dialog.Width=500; $dialog.SizeToContent='Height'; $dialog.ShowInTaskbar=$false
    $dialog.Resources.MergedDictionaries.Add($theme); $dialog.Background=$theme['BgBrush']; $dialog.Foreground=$theme['TextBrush']; $dialog.FontFamily=$window.FontFamily
    $border=[Windows.Controls.Border]::new(); $border.CornerRadius='14'; $border.BorderThickness='1'; $border.BorderBrush=$theme['LineBrush']; $border.Background=$theme['SurfaceBrush']; $border.Padding='24'; $dialog.Content=$border
    $panel=[Windows.Controls.StackPanel]::new(); $border.Child=$panel
    $eyebrow=[Windows.Controls.TextBlock]::new(); $eyebrow.Text='SYSTEMFORGE  /  NEON ARENA'; $eyebrow.Foreground=$theme['AccentBrush']; $eyebrow.FontSize=12; $panel.Children.Add($eyebrow)|Out-Null
    $heading=[Windows.Controls.TextBlock]::new(); $heading.Text=$title; $heading.FontSize=24; $heading.FontWeight='SemiBold'; $heading.Margin='0,12,0,10'; $panel.Children.Add($heading)|Out-Null
    $body=[Windows.Controls.TextBlock]::new(); $body.Text=$message; $body.TextWrapping='Wrap'; $body.FontSize=14; $body.Foreground=$theme['TextBrush']; $body.Margin='0,0,0,24'; $panel.Children.Add($body)|Out-Null
    $buttons=[Windows.Controls.StackPanel]::new(); $buttons.Orientation='Horizontal'; $buttons.HorizontalAlignment='Right'; $panel.Children.Add($buttons)|Out-Null
    if($Confirm){$cancel=[Windows.Controls.Button]::new(); $cancel.Content='Cancelar'; $cancel.Style=$theme['GhostButton']; $cancel.IsCancel=$true; $cancel.Margin='0,0,10,0'; $cancel.Add_Click({param($sender,$eventArgs) $thisWindow=[Windows.Window]::GetWindow($sender); $thisWindow.DialogResult=$false}); $buttons.Children.Add($cancel)|Out-Null}
    $ok=[Windows.Controls.Button]::new(); $ok.Content=if($Confirm){'Confirmar'}else{'OK'}; $ok.Style=if($Danger){$theme['DangerButton']}else{$theme['AccentButton']}; $ok.IsDefault=!$Confirm; $ok.Add_Click({param($sender,$eventArgs) $thisWindow=[Windows.Window]::GetWindow($sender); $thisWindow.DialogResult=$true}); $buttons.Children.Add($ok)|Out-Null
    $DialogShade.Visibility='Visible'; try { return ($dialog.ShowDialog() -eq $true) } finally {$DialogShade.Visibility='Collapsed'}
}
function Confirm-Action($message) { Show-ForgeDialog $message 'Confirmar operacao' -Confirm -Danger }
function Get-SelectedRows { foreach($row in $Results.SelectedItems){ if($null -ne $row){$row} } }
function Update-Selection {
    $selected=@(Get-SelectedRows); $bytes=($selected | Where-Object {$_.PSObject.Properties['Bytes']} | Measure-Object Bytes -Sum).Sum
    $SelectionInfo.Text=('{0} selecionados | {1:N1} MB' -f $selected.Count,([double]$bytes/1MB))
    $valid=($selected.Count -eq 1 -and $null -ne $selected[0].PSObject.Properties['Key'] -and -not [string]::IsNullOrWhiteSpace([string]$selected[0].Key))
    foreach($button in $Actions.Children){if($button.Tag -eq 'RequiresProgram'){$button.IsEnabled=$valid}}
    $SelectionHint.Text=if($valid){'Selecionado: '+$selected[0].Name}else{'Clica numa linha para selecionar um programa.'}
}

function Set-Rows($items) {
    $script:rows = @($items | Where-Object { $_ -ne $null }); $Results.ItemsSource = $null; $Results.ItemsSource = $script:rows
    $Summary.Text = "$($script:rows.Count) resultados"; if($script:rows.Count -and $script:rows[0].PSObject.Properties['Bytes']){$Summary.Text += (' | {0:N1} MB' -f (($script:rows | Measure-Object Bytes -Sum).Sum/1MB))}; $Search.Text = ''; if($filterTimer){$filterTimer.Stop()}; Update-Selection
}
function Start-Task($operation,$payload=$null,$callback=$null) {
    if($script:job){return}; $script:after=$callback; $TaskPanel.Visibility='Visible'; $TaskMessage.Text='A executar: '+$operation; $TaskElapsed.Text=''; $Busy.Visibility='Visible'; $Actions.IsEnabled=$false; $Nav.IsEnabled=$false; $Status.Text='A executar: '+$operation
    try { $ps=[PowerShell]::Create(); [void]$ps.AddScript('param($file,$op,$arg) $ErrorActionPreference="Stop"; & $file $op $arg').AddArgument($worker).AddArgument($operation).AddArgument($payload); $script:job=@{PS=$ps; Handle=$ps.BeginInvoke(); Op=$operation; Started=[DateTime]::Now; InfoCount=0} }
    catch { $Busy.Visibility='Collapsed'; $Actions.IsEnabled=$true; $Nav.IsEnabled=$true; $Status.Text=$_.Exception.Message; $TaskMessage.Text='Erro: '+$_.Exception.Message }
}
$timer=[Windows.Threading.DispatcherTimer]::new(); $timer.Interval=[TimeSpan]::FromMilliseconds(400)
$timer.Add_Tick({
    if(!$script:job){return}
    $active=$script:job
    $TaskElapsed.Text=('Tempo: {0:mm\:ss}' -f ([DateTime]::Now-$active.Started))
    if($active.PS.Streams.Information.Count -gt $active.InfoCount){$active.InfoCount=$active.PS.Streams.Information.Count; $TaskMessage.Text=[string]$active.PS.Streams.Information[$active.InfoCount-1].MessageData}
    if(!$active.Handle.IsCompleted){return}
    $j=$script:job; $script:job=$null
    try { $out=@($j.PS.EndInvoke($j.Handle)); if($j.PS.Streams.Error.Count){throw ($j.PS.Streams.Error | Out-String)}; if($j.Op -notin @('AppUpdate','AppDownload','Uninstall')){Set-Rows $out}; $Status.Text='Operacao concluida; consulta os resultados'; $TaskMessage.Text=$Status.Text; if($j.Op -eq 'Uninstall' -and $out.Count){$TaskMessage.Text="$($out[0].Name): $($out[0].Value) | $($out[0].Detail)"; $Status.Text=$out[0].Value; if($out[0].StillInstalled -eq $false -and $out[0].Key){$remaining=@($script:rows | Where-Object {$_.Key -ne $out[0].Key}); Set-Rows $remaining}; [void](Show-ForgeDialog $TaskMessage.Text 'Resultado da desinstalacao')}; Write-Log "$($j.Op): $($out.Count) resultados"; if($script:after){& $script:after $out} }
    catch { $Status.Text='Erro: '+$_.Exception.Message; $TaskMessage.Text=$Status.Text; Write-Log $Status.Text; [void](Show-ForgeDialog $_.Exception.Message 'Erro na operacao') }
    finally { $j.PS.Dispose(); $Busy.Visibility='Collapsed'; $Actions.IsEnabled=$true; $Nav.IsEnabled=$true }
}); $timer.Start()
function Check-Updates {
 if(!$env:SF_REPO -or !$env:SF_EXE){$Status.Text='Atualizacoes: configura o repositorio na compilacao.';return}
 Start-Task 'AppUpdate' $null {
 param($items)
 if(!$items.Count){$Status.Text='Ja tens a ultima versao.';return}
 $u=$items[0]; if(!(Confirm-Action "Versao $($u.Version) disponivel. Descarregar e reiniciar?")){return}
 $script:pendingUpdate=$u
 }
}
$script:pendingUpdate=$null
$updateTimer=[Windows.Threading.DispatcherTimer]::new();$updateTimer.Interval=[TimeSpan]::FromSeconds(5)
$updateTimer.Add_Tick({
 if($script:job){return}
 if($script:pendingUpdate){$u=$script:pendingUpdate;$script:pendingUpdate=$null;Start-Task 'AppDownload' $u {
 param($items)
 if(!$items.Count){return};$u=$items[0];$stage=Join-Path $data ('update-'+[guid]::NewGuid().ToString());New-Item -ItemType Directory -Path $stage|Out-Null
 $helper=Join-Path $stage 'Updater.ps1';Copy-Item -LiteralPath (Join-Path $root 'Updater.ps1') -Destination $helper
 $arg='-NoProfile -ExecutionPolicy Bypass -STA -File "{0}" -Mode Apply -Target "{1}" -ExpectedHash {2} -Download "{3}" -LauncherPid {4}' -f $helper,$env:SF_EXE,$u.Hash,$u.Path,$env:SF_PID
 Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $arg; $window.Close()
 };return}
 if(!$script:updateChecked -and $env:SF_REPO -and !$script:admin -and $script:page -eq 'Overview'){$script:updateChecked=$true;Check-Updates}
});$updateTimer.Start()
function Add-Action($label,$handler,$accent=$false) { $b=[Windows.Controls.Button]::new(); $b.Content=$label; $b.Margin='0,0,8,8'; $b.Padding='14,9'; $b.Style=$theme['GhostButton']; if($accent){$b.Style=$theme['AccentButton']}; $b.Add_Click($handler); if($label -in @('Desinstalar selecionado','Possiveis residuos')){$b.Tag='RequiresProgram';$b.IsEnabled=$false}; if($label -eq 'Desinstalar selecionado'){$b.Style=$theme['DangerButton']}; [void]$Actions.Children.Add($b) }
function Choose-Folder($op) { Add-Type -AssemblyName System.Windows.Forms; $d=New-Object Windows.Forms.FolderBrowserDialog; $d.Description='Escolhe a pasta a analisar'; try{if($d.ShowDialog() -eq 'OK'){Start-Task $op $d.SelectedPath}}finally{$d.Dispose()} }
function Selected-Rows { Get-SelectedRows }
function Require-Admin { if(!$script:admin){$Status.Text='Esta operacao exige executar como administrador.'; return $false}; return $true }
function Open-Page($name) {
    $TaskPanel.Visibility='Collapsed'; $script:page=$name; $Results.SelectionMode=if($name -eq 'Advanced Uninstaller'){'Single'}else{'Extended'}; $SelectionHint.Visibility=if($name -eq 'Advanced Uninstaller'){'Visible'}else{'Collapsed'}; $TitleText.Text=$name; $Actions.Children.Clear(); Set-Rows @(); $Cards.Visibility='Collapsed'; $fade=[Windows.Media.Animation.DoubleAnimation]::new(0.65,1.0,[Windows.Duration]::new([TimeSpan]::FromMilliseconds(160)));$TitleText.BeginAnimation([Windows.UIElement]::OpacityProperty,$fade); $Status.Text='Pronto'; $Subtitle.Text='Ferramentas locais | Windows PowerShell'
    switch($name){
        'Overview' { $Subtitle.Text='Estado real do computador'; $Cards.Visibility='Visible'; Add-Action 'Atualizar' {Start-Task 'Overview' } $true; Start-Task 'Overview' }
        'Smart Scan' { $Subtitle.Text='Analise sem modificar o computador'; Add-Action 'Analisar sistema' {Start-Task 'SmartScan'} $true }
        'System Cleaner' { $Subtitle.Text='Seleciona ficheiros temporarios apos a analise. Apenas ficheiros antigos em pastas permitidas.'; Add-Action 'Analisar' {Start-Task 'Cleaner'} $true; Add-Action 'Resumo por categoria' {Start-Task 'CleanerSummary'}; Add-Action 'Selecionar todos' {$Results.SelectAll()}; Add-Action 'Reciclar selecionados' {$s=@(Selected-Rows); if($s.Count -and (Confirm-Action "Enviar $($s.Count) ficheiros para a reciclagem?")){Start-Task 'RecycleClean' $s}}; Add-Action 'Excluir selecionados' {$s=@(Selected-Rows);if($s.Count){Start-Task 'CleanerExclude' $s}}; Add-Action 'Ver exclusoes' {Start-Task 'CleanerExclusions'}; Add-Action 'Limpar exclusoes' {if(Confirm-Action 'Remover todas as exclusoes?'){Start-Task 'CleanerResetExclusions'}}; Add-Action 'Eliminar selecionados' { $s=@(Selected-Rows); if($s.Count -and (Confirm-Action "Eliminar permanentemente $($s.Count) ficheiros selecionados?")){Start-Task 'Clean' $s} } }
        'Driver Manager' { $Subtitle.Text='Inventario de drivers assinados e backup. Atualizacoes atraves do Windows Update.'; Add-Action 'Listar drivers' {Start-Task 'Drivers'} $true; Add-Action 'Procurar atualizacoes oficiais' {Start-Task 'DriverUpdates'}; Add-Action 'Instalar driver selecionado' {$s=@(Selected-Rows);if($s.Count -eq 1 -and $s[0].UpdateId -and (Require-Admin) -and (Confirm-Action 'Instalar driver oficial? Sera feito backup e pedido ponto de restauro. Pode exigir reinicio.')){Start-Task 'DriverInstall' $s[0]}}; Add-Action 'Windows Update' {Start-Process 'ms-settings:windowsupdate'}; Add-Action 'Drivers com problemas' {Start-Task 'ProblemDevices'}; Add-Action 'Backup de drivers' {if(Require-Admin){Start-Task 'DriverBackup' $data}}; Add-Action 'Gestor de dispositivos' {Start-Process devmgmt.msc}; Start-Task 'Drivers' }
        'Advanced Uninstaller' { $Subtitle.Text='Seleciona uma aplicacao para executar o desinstalador oficial. Os residuos sao apenas para revisao manual.'; Add-Action 'Listar programas' {Start-Task 'Programs'} $true; Add-Action 'Desinstalar selecionado' {$s=@(); if($null -ne $Results.SelectedItem){$s=@($Results.SelectedItem)}; if($s.Count -ne 1 -or !$s[0].Key){[void](Show-ForgeDialog 'Seleciona um programa da lista de programas instalados.' 'Selecao necessaria');return}; if($script:admin){[void](Show-ForgeDialog 'Fecha e abre o SystemForge sem administrador. O desinstalador oficial pedira permissoes se necessario.' 'Permissoes');return}; if(Confirm-Action "Desinstalar $($s[0].Name)? Conclui a operacao na janela oficial do programa."){Start-Task 'Uninstall' $s[0]}}; Add-Action 'Possiveis residuos' {$s=@(Selected-Rows);if($s.Count -eq 1 -and $s[0].Key){Start-Task 'ResidualReview' $s[0]}}; Add-Action 'Residuos apos desinstalacao' {Start-Task 'ResidualHistory'}; Add-Action 'Listar apps Store' {Start-Task 'StoreApps'}; Add-Action 'Aplicacoes Windows' {Start-Process 'ms-settings:appsfeatures'}; Start-Task 'Programs' }
        'Performance' { Add-Action 'Processos' {Start-Task 'Processes'} $true; Add-Action 'Arranque' {Start-Task 'Startup'}; Add-Action 'Servicos' {Start-Task 'Services'}; Add-Action 'Consumo de memoria' {Start-Task 'MemoryConsumers'}; Add-Action 'GPU / hardware' {Start-Task 'Hardware'}; Add-Action 'Arranque editavel' {Start-Task 'StartupManage'}; Add-Action 'Desativar entrada' {$s=@(Selected-Rows);if($s.Count -eq 1 -and $s[0].StartupKey -and (Confirm-Action 'Desativar esta entrada com backup?')){Start-Task 'StartupDisable' $s[0]}}; Add-Action 'Backups arranque' {Start-Task 'StartupBackups'}; Add-Action 'Restaurar entrada' {$s=@(Selected-Rows);if($s.Count -eq 1 -and $s[0].BackupPath -and (Confirm-Action 'Restaurar entrada de arranque?')){Start-Task 'StartupRestore' $s[0]}}; Add-Action 'GPU engines' {Start-Task 'GPUUsage'}; Add-Action 'Sensores ACPI' {Start-Task 'Thermal'}; Add-Action 'Gerir arranque' {Start-Process 'ms-settings:startupapps'}; Start-Task 'Processes' }
        'Gaming Optimization' { $Subtitle.Text='Planos de energia oficiais do Windows, sem alterar seguranca ou RAM.'; Add-Action 'Planos de energia' {Start-Task 'Power'} $true; Add-Action 'Equilibrado' {if(Confirm-Action 'Ativar plano equilibrado?'){Start-Task 'PowerSet' 'SCHEME_BALANCED'}}; Add-Action 'Alto desempenho' {if(Confirm-Action 'Ativar alto desempenho? Pode aumentar consumo e temperatura.'){Start-Task 'PowerSet' 'SCHEME_MIN'}}; Add-Action 'Reverter plano' {if(Confirm-Action 'Repor o plano anterior?'){Start-Task 'PowerUndo'}}; Add-Action 'Poupanca' {if(Confirm-Action 'Ativar poupanca de energia?'){Start-Task 'PowerSet' 'SCHEME_MAX'}}; Start-Task 'Power' }
        'Privacy & Security' { Add-Action 'Verificar seguranca' {Start-Task 'Security'} $true; Add-Action 'Perfis de browsers' {Start-Task 'BrowserPrivacy'}; Add-Action 'Privacidade Windows' {Start-Process 'ms-settings:privacy'}; Add-Action 'Seguranca Windows' {Start-Process 'windowsdefender:'}; Start-Task 'Security' }
        'Toolbox' { Add-Action 'Informacao do sistema' {Start-Task 'Overview'} $true; Add-Action 'Ficheiros grandes' {Choose-Folder 'LargeFiles'}; Add-Action 'Duplicados SHA256' {Choose-Folder 'Duplicates'}; Add-Action 'Espaco por pasta' {Choose-Folder 'FolderUsage'}; Add-Action 'Saude dos discos' {Start-Task 'DiskHealth'}; Add-Action 'Discos' {Start-Task 'Disks'}; Add-Action 'Rede' {Start-Task 'Network'}; Add-Action 'Limpar DNS' {if(Confirm-Action 'Limpar cache DNS?'){Start-Task 'DNS'}}; Add-Action 'SFC verificar' {if(Require-Admin){Start-Task 'SFC'}}; Add-Action 'DISM verificar' {if(Require-Admin){Start-Task 'DISM'}}; Add-Action 'SFC reparar' {if((Require-Admin) -and (Confirm-Action 'Executar reparacao SFC do Windows?')){Start-Task 'RepairSFC'}}; Add-Action 'DISM reparar' {if((Require-Admin) -and (Confirm-Action 'Executar DISM RestoreHealth?')){Start-Task 'RepairDISM'}} }
        'Backup & Restore' { Add-Action 'Pontos de restauro' {Start-Task 'RestoreList'} $true; Add-Action 'Criar ponto' {if((Require-Admin) -and (Confirm-Action 'Criar ponto de restauro do Windows?')){Start-Task 'RestoreCreate'}}; Add-Action 'Restauro Windows' {Start-Process rstrui.exe}; Add-Action 'Abrir backups' {Start-Process explorer.exe $data} }
        'Activity History' { Add-Action 'Atualizar historico' {Start-Task 'History' $log} $true; Start-Task 'History' $log }
        'Settings' { $Subtitle.Text="SystemForge $(if($env:SF_VERSION){$env:SF_VERSION}else{'0.7.0'}) | PowerShell $($PSVersionTable.PSVersion) | Administrador: $script:admin"; Add-Action 'Verificar atualizacoes' {if(!$script:admin){Check-Updates}else{$Status.Text='Abre sem administrador para atualizar.'}}; Add-Action 'Criar atalho no ambiente de trabalho' {try {if(!$env:SF_EXE){throw 'Abre a versao EXE primeiro.'}; $shell=New-Object -ComObject WScript.Shell; $link=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'SystemForge.lnk')); $link.TargetPath=$env:SF_EXE; $link.IconLocation=($stableIcon+',0'); $link.WorkingDirectory=(Split-Path -Parent $env:SF_EXE); $link.Save(); $Status.Text='Atalho SystemForge criado.'}catch{$Status.Text=$_.Exception.Message}}; Add-Action 'Abrir dados locais' {Start-Process explorer.exe $data}; Add-Action 'Executar como administrador' {if($env:SF_EXE){Start-Process -FilePath $env:SF_EXE -Verb RunAs;return};Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$(Join-Path $root 'SystemForge.ps1')`""}; Set-Rows @([pscustomobject]@{Name='Privacidade';Detail='Sem telemetria propria';Value='Local'},[pscustomobject]@{Name='Tema';Detail='Neon Arena original do AimForge';Value='WPF'}) }
    }
}
$filterTimer=[Windows.Threading.DispatcherTimer]::new();$filterTimer.Interval=[TimeSpan]::FromMilliseconds(300)
$filterTimer.Add_Tick({$filterTimer.Stop();$q=$Search.Text;if([string]::IsNullOrWhiteSpace($q)){if($Results.ItemsSource -ne $script:rows){$Results.ItemsSource=$script:rows};return};$Results.ItemsSource=@($script:rows | Where-Object { ("$($_.Name) $($_.Detail) $($_.Value)").IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0 })})
$ExportResults.Add_Click({
 try{if(!$Results.Items.Count){$Status.Text='Sem resultados para exportar.';return};$dialog=[Microsoft.Win32.SaveFileDialog]::new();$dialog.Filter='CSV (*.csv)|*.csv';$dialog.FileName='SystemForge-results.csv';if($dialog.ShowDialog($window)){$Results.ItemsSource | Select-Object Name,Detail,Value | ForEach-Object { $r=$_; [pscustomobject]@{Name=([string]$r.Name -replace '^[=+@-]',"'`$0");Detail=([string]$r.Detail -replace '^[=+@-]',"'`$0");Value=([string]$r.Value -replace '^[=+@-]',"'`$0")} } | Export-Csv -LiteralPath $dialog.FileName -NoTypeInformation -Encoding UTF8;$Status.Text='CSV exportado'}}catch{$Status.Text=$_.Exception.Message}
})
$Results.Add_SelectionChanged({Update-Selection})
$Results.Add_PreviewMouseLeftButtonDown({
    param($sender,$eventArgs)
    if($script:page -ne 'Advanced Uninstaller' -or $script:job){return}
    $source=$eventArgs.OriginalSource
    if($source -isnot [Windows.DependencyObject]){return}
    $row=[Windows.Controls.ItemsControl]::ContainerFromElement($Results,$source)
    if($row -is [Windows.Controls.DataGridRow]){
        $Results.SelectedItem=$row.Item; $row.IsSelected=$true; Update-Selection
    }
})
$OpenLocation.Add_Click({try{$r=@(Get-SelectedRows);if($r.Count -ne 1){throw 'Seleciona um resultado.'};$path=if($r[0].PSObject.Properties['Path']){$r[0].Path}else{$r[0].Detail};if(!(Test-Path -LiteralPath $path)){throw 'Este resultado nao tem um caminho local existente.'};$item=Get-Item -LiteralPath $path;if($item.PSIsContainer){Start-Process explorer.exe -ArgumentList ('"'+$item.FullName+'"')}else{Start-Process explorer.exe -ArgumentList ('/select,"'+$item.FullName+'"')}}catch{$Status.Text=$_.Exception.Message}})
$Search.Add_TextChanged({$filterTimer.Stop();$filterTimer.Start()})
$pages=@('Overview','Smart Scan','System Cleaner','Driver Manager','Advanced Uninstaller','Performance','Gaming Optimization','Privacy & Security','Toolbox','Backup & Restore','Activity History','Settings')
$icons=@('M3 3h6v6H3zM11 3h6v6h-6zM3 11h6v6H3zM11 11h6v6h-6z','M8 3a5 5 0 1 0 0 10a5 5 0 1 0 0-10M12 12l5 5','M4 5h12M7 5V3h6v2M5 5l1 12h8l1-12','M4 4h12v12H4zM7 7h6v6H7z','M3 5h14v12H3zM7 9h6M10 6v6','M2 14l4-5 4 3 6-8','M3 7h14v8H3zM6 9v4M4 11h4M13 10h1','M10 2l7 3v6l-7 7-7-7V5z','M3 6h14v11H3zM7 6V3h6v3','M3 4h14v12H3zM7 8h6v5H7z','M10 3a7 7 0 1 0 0 14a7 7 0 1 0 0-14M10 6v4l3 2','M10 5a5 5 0 1 0 0 10a5 5 0 1 0 0-10M10 2v3M10 15v3')
for($i=0;$i -lt $pages.Count;$i++){ $b=[Windows.Controls.RadioButton]::new(); $b.Content=$pages[$i]; $b.Tag=$icons[$i]; $b.GroupName='Nav'; $b.Style=$theme['SideNav']; $b.Add_Checked({param($sender,$e) Open-Page ([string]$sender.Content)}); [void]$Nav.Children.Add($b) }
$Minimize.Add_Click({$window.WindowState='Minimized'}); $Maximize.Add_Click({if($window.WindowState -eq 'Maximized'){$window.WindowState='Normal'}else{$window.WindowState='Maximized'}}); $Close.Add_Click({$window.Close()}); $Header.Add_MouseLeftButtonDown({if($_.ClickCount -eq 2){if($window.WindowState -eq 'Maximized'){$window.WindowState='Normal'}else{$window.WindowState='Maximized'}}else{$window.DragMove()}})
$window.Add_Closing({param($sender,$e) if($script:job){$e.Cancel=$true; $Status.Text='Aguarda a conclusao da operacao antes de fechar.'}})
$monitor=[Windows.Threading.DispatcherTimer]::new(); $monitor.Interval=[TimeSpan]::FromSeconds(5)
$script:metrics=$null
$script:metricPS=[PowerShell]::Create()
$script:history=@{CPU=[Collections.Generic.Queue[double]]::new();RAM=[Collections.Generic.Queue[double]]::new();Disk=[Collections.Generic.Queue[double]]::new()}
function Plot-Metric($name,$value,$line){
 $h=$script:history[$name];$h.Enqueue([math]::Max(0,[math]::Min(100,[double]$value)));while($h.Count -gt 40){[void]$h.Dequeue()}
 $points=[Windows.Media.PointCollection]::new();$i=40-$h.Count;foreach($n in $h){$points.Add([Windows.Point]::new(($i*240/39),(30-($n*28/100))));$i++};$line.Points=$points
}

$monitor.Add_Tick({
    if($script:metrics -and $script:metrics.Handle.IsCompleted){$m=$script:metrics;$script:metrics=$null;try{$v=@($m.PS.EndInvoke($m.Handle));if($v.Count){$x=$v[0];$CpuValue.Text="$($x.CPU)%";$RamValue.Text="$($x.RAM)%";$DiskValue.Text="$($x.Disk)%";$CpuBar.Value=$x.CPU;$RamBar.Value=$x.RAM;$DiskBar.Value=$x.Disk;Plot-Metric CPU $x.CPU $CpuGraph;Plot-Metric RAM $x.RAM $RamGraph;Plot-Metric Disk $x.Disk $DiskGraph}}catch{}finally{$m.PS.Commands.Clear();$m.PS.Streams.ClearStreams()}}
    if(!$script:metrics -and $script:page -eq 'Overview' -and $window.WindowState -ne 'Minimized' -and !$script:job){ $mp=$script:metricPS;[void]$mp.AddScript('$c=Get-CimInstance Win32_Processor; $o=Get-CimInstance Win32_OperatingSystem; $d=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID=''$env:SystemDrive''"; [pscustomobject]@{CPU=[math]::Round(($c|Measure-Object LoadPercentage -Average).Average);RAM=[math]::Round(100*(1-$o.FreePhysicalMemory/$o.TotalVisibleMemorySize));Disk=if($d.Size){[math]::Round(100*(1-$d.FreeSpace/$d.Size))}else{0}}');$script:metrics=@{PS=$mp;Handle=$mp.BeginInvoke()} }
});$monitor.Start()
$window.Add_Closed({$timer.Stop();$monitor.Stop();$updateTimer.Stop();$filterTimer.Stop();if($script:metrics){$script:metrics.PS.Stop()};$script:metricPS.Dispose()}); if($env:SF_UI_TEST -eq '1'){
 $script:page='Advanced Uninstaller'; $Results.SelectionMode='Single'; Add-Action 'Desinstalar selecionado' {};
 Set-Rows @([pscustomobject]@{Name='Test A';Detail='Test';Value='1 MB';Key='test-a'},[pscustomobject]@{Name='Test B';Detail='Test';Value='2 MB';Key='test-b'});
 $Results.SelectedIndex=0; Update-Selection; if(@(Get-SelectedRows).Count -ne 1 -or $Results.SelectedItem.Key -ne 'test-a' -or !$Actions.Children[0].IsEnabled){throw 'Selection test failed'}
 $Results.SelectedIndex=-1; Update-Selection; if($Actions.Children[0].IsEnabled){throw 'Empty selection test failed'}
 $timer.Stop();$monitor.Stop();$updateTimer.Stop();$filterTimer.Stop();$script:metricPS.Dispose(); Write-Output 'WPF selection smoke test passed';return
}; $Nav.Children[0].IsChecked=$true; [void]$window.ShowDialog()

param([string]$Mode='auto')
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$root=Split-Path -Parent $PSScriptRoot
$core=Join-Path $PSScriptRoot 'install-buildbook.ps1'
$functionNewShortcuts = {
  param([string]$InstallPath)
  $shell=New-Object -ComObject WScript.Shell
  $start=Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Buildbook';New-Item $start -ItemType Directory -Force|Out-Null
  $desktop=[Environment]::GetFolderPath('Desktop')
  $hostScript=Join-Path $InstallPath 'scripts\launch-buildbook.ps1'
  $target=(Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe')
  $removeScript=Join-Path $InstallPath 'scripts\uninstall-buildbook.ps1'
  $stopScript=Join-Path $InstallPath 'scripts\stop-buildbook-local-host.ps1'
  $updateScript=Join-Path $InstallPath 'scripts\install-buildbook.ps1'
  foreach($folder in @($desktop,$start)){$lnk=$shell.CreateShortcut((Join-Path $folder 'Buildbook.lnk'));$lnk.TargetPath=$target;$lnk.Arguments='-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$hostScript+'"';$lnk.WorkingDirectory=$InstallPath;$lnk.Description='Buildbook';$lnk.Save()}
  $lnk=$shell.CreateShortcut((Join-Path $start 'Удалить Buildbook.lnk'));$lnk.TargetPath=$target;$lnk.Arguments='-NoLogo -NoProfile -ExecutionPolicy Bypass -File "'+$removeScript+'"';$lnk.WorkingDirectory=$InstallPath;$lnk.Description='Удалить Buildbook';$lnk.Save()
  $lnk=$shell.CreateShortcut((Join-Path $start 'Обновить Buildbook.lnk'));$lnk.TargetPath=$target;$lnk.Arguments='-NoLogo -NoProfile -ExecutionPolicy Bypass -File "'+$updateScript+'" -Mode update -InstallRoot "'+$InstallPath+'"';$lnk.WorkingDirectory=$InstallPath;$lnk.Description='Обновить Buildbook';$lnk.Save()
  $lnk=$shell.CreateShortcut((Join-Path $start 'Остановить Buildbook.lnk'));$lnk.TargetPath=$target;$lnk.Arguments='-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$stopScript+'"';$lnk.WorkingDirectory=$InstallPath;$lnk.Description='Остановить Buildbook';$lnk.Save()
}
$saved=Join-Path $env:LOCALAPPDATA 'Buildbook\install-path.json'
$default=Join-Path $env:LOCALAPPDATA 'Programs\Buildbook'
if(Test-Path $saved){try{$default=[string]((Get-Content $saved -Raw|ConvertFrom-Json).installPath)}catch{}}
$form=New-Object Windows.Forms.Form
$form.Text='Buildbook — мастер установки';$form.StartPosition='CenterScreen';$form.Size=New-Object Drawing.Size(620,440);$form.MinimumSize=$form.Size;$form.BackColor=[Drawing.Color]::FromArgb(20,29,32);$form.ForeColor=[Drawing.Color]::White
$title=New-Object Windows.Forms.Label;$title.Text='Buildbook';$title.Font=New-Object Drawing.Font('Segoe UI',22,[Drawing.FontStyle]::Bold);$title.Location=New-Object Drawing.Point(28,22);$title.AutoSize=$true;$form.Controls.Add($title)
$sub=New-Object Windows.Forms.Label;$sub.Text='Безопасная установка и обновление локального приложения';$sub.Location=New-Object Drawing.Point(31,65);$sub.AutoSize=$true;$form.Controls.Add($sub)
$modeLabel=New-Object Windows.Forms.Label;$modeLabel.Text='Режим';$modeLabel.Location=New-Object Drawing.Point(32,112);$modeLabel.AutoSize=$true;$form.Controls.Add($modeLabel)
$modeBox=New-Object Windows.Forms.ComboBox;$modeBox.DropDownStyle='DropDownList';$modeBox.Location=New-Object Drawing.Point(32,134);$modeBox.Size=New-Object Drawing.Size(540,28);[void]$modeBox.Items.AddRange(@('Автоматически','Установить','Обновить','Восстановить'));$modeBox.SelectedIndex=0;$form.Controls.Add($modeBox)
$pathLabel=New-Object Windows.Forms.Label;$pathLabel.Text='Папка установки';$pathLabel.Location=New-Object Drawing.Point(32,181);$pathLabel.AutoSize=$true;$form.Controls.Add($pathLabel)
$pathBox=New-Object Windows.Forms.TextBox;$pathBox.Location=New-Object Drawing.Point(32,203);$pathBox.Size=New-Object Drawing.Size(440,28);$pathBox.Text=$default;$form.Controls.Add($pathBox)
$browse=New-Object Windows.Forms.Button;$browse.Text='Обзор…';$browse.Location=New-Object Drawing.Point(482,202);$browse.Size=New-Object Drawing.Size(90,30);$browse.Add_Click({$d=New-Object Windows.Forms.FolderBrowserDialog;$d.Description='Выберите родительскую папку Buildbook';if($d.ShowDialog() -eq 'OK'){$pathBox.Text=$d.SelectedPath}});$form.Controls.Add($browse)
$launch=New-Object Windows.Forms.CheckBox;$launch.Text='Запустить Buildbook после установки';$launch.Checked=$true;$launch.Location=New-Object Drawing.Point(32,249);$launch.AutoSize=$true;$form.Controls.Add($launch)
$autoStart=New-Object Windows.Forms.CheckBox;$autoStart.Text='Запускать Buildbook при входе в Windows';$autoStart.Checked=$false;$autoStart.Location=New-Object Drawing.Point(32,273);$autoStart.AutoSize=$true;$form.Controls.Add($autoStart)
$shortcuts=New-Object Windows.Forms.CheckBox
$shortcuts.Text='Создать ярлыки Buildbook'
$shortcuts.Checked=$true
$shortcuts.Location=New-Object Drawing.Point(32,297)
$shortcuts.AutoSize=$true
$form.Controls.Add($shortcuts)
$status=New-Object Windows.Forms.Label;$status.Text='Готово к запуску';$status.Location=New-Object Drawing.Point(32,322);$status.AutoSize=$true;$form.Controls.Add($status)
$progress=New-Object Windows.Forms.ProgressBar;$progress.Location=New-Object Drawing.Point(32,345);$progress.Size=New-Object Drawing.Size(540,12);$progress.Minimum=0;$progress.Maximum=100;$progress.Value=0;$form.Controls.Add($progress)
$openLog=New-Object Windows.Forms.Button;$openLog.Text='Открыть журнал';$openLog.Location=New-Object Drawing.Point(32,365);$openLog.Size=New-Object Drawing.Size(125,32);$openLog.Add_Click({$log=Join-Path $env:LOCALAPPDATA 'Buildbook\logs\install.log';if(Test-Path $log){Start-Process notepad.exe $log}else{[Windows.Forms.MessageBox]::Show('Журнал ещё не создан.','Buildbook')|Out-Null}});$form.Controls.Add($openLog)
$copyInfo=New-Object Windows.Forms.Button;$copyInfo.Text='Скопировать ошибку';$copyInfo.Location=New-Object Drawing.Point(167,365);$copyInfo.Size=New-Object Drawing.Size(125,32);$copyInfo.Add_Click({$log=Join-Path $env:LOCALAPPDATA 'Buildbook\logs\install.log';$text=if(Test-Path $log){Get-Content $log -Tail 30 -ErrorAction SilentlyContinue|Out-String}else{$status.Text};[Windows.Forms.Clipboard]::SetText([string]$text);$status.Text='Диагностика скопирована в буфер обмена.'});$form.Controls.Add($copyInfo)
$cancel=New-Object Windows.Forms.Button;$cancel.Text='Отмена';$cancel.Location=New-Object Drawing.Point(382,365);$cancel.Size=New-Object Drawing.Size(90,32);$cancel.Add_Click({$form.Close()});$form.Controls.Add($cancel)
$go=New-Object Windows.Forms.Button;$go.Text='Продолжить';$go.Location=New-Object Drawing.Point(482,365);$go.Size=New-Object Drawing.Size(90,32);$go.BackColor=[Drawing.Color]::FromArgb(60,200,190);$go.Add_Click({
  if([string]::IsNullOrWhiteSpace($pathBox.Text)){$status.Text='Выберите папку установки.';return}
  $selected=$modeBox.SelectedIndex; $argMode=@('auto','install','update','repair')[$selected];$path=[IO.Path]::GetFullPath($pathBox.Text)
  if([IO.Path]::GetFileName($path.TrimEnd([char]92)) -ine 'Buildbook'){$path=Join-Path $path 'Buildbook'}
  $status.Text='Выполняется установка. Не закрывайте окно…';$go.Enabled=$false;$browse.Enabled=$false;$modeBox.Enabled=$false
  $cancel.Enabled=$false
  $pathBox.Enabled=$false
  try {
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=Join-Path $PSHOME 'powershell.exe'
    $psi.Arguments='-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "'+$core+'" -Mode '+$argMode+' -InstallRoot "'+$path+'"'+($(if(-not $launch.Checked){' -NoLaunch'}else{''}))
    $psi.UseShellExecute=$false
    $psi.CreateNoWindow=$true
    $process=[Diagnostics.Process]::Start($psi)
    try {
      while(-not $process.HasExited){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 100}
      $code=$process.ExitCode
    } finally { $process.Dispose() }
  } catch {
    $status.Text='Не удалось запустить установку: '+$_.Exception.Message
    $go.Enabled=$true;$browse.Enabled=$true;$modeBox.Enabled=$true
    return
  } finally { $cancel.Enabled=$true;$pathBox.Enabled=$true }
  if($code -eq 0){if($shortcuts.Checked){& $functionNewShortcuts $path};if($autoStart.Checked){$startup=[Environment]::GetFolderPath('Startup');$shell=New-Object -ComObject WScript.Shell;$lnk=$shell.CreateShortcut((Join-Path $startup 'Buildbook.lnk'));$lnk.TargetPath=(Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe');$lnk.Arguments='-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+(Join-Path $path 'scripts\start-buildbook-local-host.ps1')+'"';$lnk.WorkingDirectory=$path;$lnk.Save()};$status.Text='Готово. Buildbook успешно установлен.';[Windows.Forms.MessageBox]::Show('Установка Buildbook завершена.','Buildbook',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null;$form.Close()}else{$status.Text='Установка завершилась с ошибкой (код '+$code+').';$go.Text='Повторить';$go.Enabled=$true;$browse.Enabled=$true;$modeBox.Enabled=$true}
});$form.Controls.Add($go);$form.AcceptButton=$go;$form.CancelButton=$cancel;$form.AutoScaleMode=[Windows.Forms.AutoScaleMode]::Font;$form.AutoScroll=$true;$form.KeyPreview=$true;$modeBox.TabIndex=0;$pathBox.TabIndex=1;$browse.TabIndex=2;$launch.TabIndex=3;$autoStart.TabIndex=4;$openLog.TabIndex=5;$copyInfo.TabIndex=6;$cancel.TabIndex=7;$go.TabIndex=8
$timer=New-Object Windows.Forms.Timer;$timer.Interval=300;$timer.Add_Tick({$log=Join-Path $env:LOCALAPPDATA 'Buildbook\logs\install.log';if(Test-Path $log){$last=Get-Content $log -Tail 1 -ErrorAction SilentlyContinue;if($last){$status.Text=$last -replace '^\[[^]]+\]\s*\w+\s*','';if($status.Text -match 'Провер|систем'){ $progress.Value=10 }elseif($status.Text -match 'скач|архив'){ $progress.Value=30 }elseif($status.Text -match 'копи|резерв'){ $progress.Value=50 }elseif($status.Text -match 'установ|файл'){ $progress.Value=70 }elseif($status.Text -match 'запуск|хост'){ $progress.Value=90 }elseif($status.Text -match 'заверш'){ $progress.Value=100 }}}});$timer.Start()
$form.Add_FormClosing({if(-not $cancel.Enabled){$_.Cancel=$true}})
$closeRequest = $null
$closeTimer = New-Object Windows.Forms.Timer
try {
  if ($env:BUILDBOOK_SETUP_CLOSE_EVENT) {
    $closeRequest = [Threading.EventWaitHandle]::OpenExisting($env:BUILDBOOK_SETUP_CLOSE_EVENT)
    $closeTimer.Interval = 200
    $closeTimer.Add_Tick({
      if ($closeRequest.WaitOne(0) -and $cancel.Enabled) { $form.Close() }
    })
    $closeTimer.Start()
  }
  [void]$form.ShowDialog()
} finally {
  $closeTimer.Dispose()
  if ($closeRequest) { $closeRequest.Dispose() }
}

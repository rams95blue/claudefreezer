param($action='watch',$guard='no',$length='60',$cowork='no',$sid='',$fileOpt='no',$requestId='',$recover='no')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$sys=[Environment]::SystemDirectory
$env:PSModulePath=$sys+'\WindowsPowerShell\v1.0\Modules'
$env:Path=$sys+';'+(Split-Path $sys)
Set-Location -LiteralPath $sys
$family='Claude_pzs8sxrjxfjjc'
$svc='CoworkVMService'
$task='ClaudeFreezer-Guard-81C2'
$tag='ClaudeFreezer.81C2.'
$key='SOFTWARE\ClaudeFreezer81C2'
$r=[Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($key)
function put($k,$v){$r.SetValue($k,[string]$v)}
function val($k){$r.GetValue($k,'')}
function note($v){
 $s=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')+'  '+$v
 $hist=@($s)+@((val 'Log') -split '[\r\n]+' | Select-Object -First 79)
 put 'Log' ($hist -join ([Environment]::NewLine))
}
$errors=New-Object 'System.Collections.Generic.List[string]'
$events=New-Object 'System.Collections.Generic.List[object]'
function record($category,$detail){
 $events.Add([pscustomobject]@{Category=$category;Detail=$detail})
}
function report {
 if($action -eq 'watch' -and !$events.Count -and !$errors.Count){return}
 $nl=[Environment]::NewLine
 $label=@{restore='Unfreeze';freeze='Freeze';open='Temporary access';watch='Guard scan';repair='Scan and repair';stop='Stop guards'}[$action]
 $lines=@($label+'   /   '+(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
 if($errors.Count){$lines+='INCOMPLETE   /   Review warnings below.'}
 if(!$events.Count){$lines+='No changes recorded.'}
 $groups=@($events | Group-Object -Property Category)
 foreach($group in $groups){$lines+=('{0,3}   {1}' -f $group.Count,$group.Name)}
 $lines+=$nl+'LOCAL SETTINGS'+$nl+'HKLM\'+$key
 $lines+='History and rollback data are stored in the registry. No report file is created.'
 if($errors.Count){$lines+=$nl+'WARNINGS';$lines+=$errors.ToArray()}
 foreach($group in $groups){
  $lines+=$nl+$group.Name.ToUpperInvariant()
  foreach($e in $group.Group){$lines+='- '+$e.Detail}
 }
 $text=$lines -join $nl
 if($text.Length -gt 48000){$text=$text.Substring(0,47950)+$nl+'Details truncated.'}
 if($action -eq 'watch'){put 'GuardReport' $text}else{put 'Report' $text;put 'ReportOwner' $requestId}
}
function warn($v){$errors.Add([string]$v)}
function protect($b){try{& $b}catch{warn ($_.Exception.Message+' [line '+$_.InvocationInfo.ScriptLineNumber+']')}}
function packlist {
 @($manager.FindPackages() | Where-Object {$_.Id.FamilyName -eq $family} | Sort-Object -Property {$_.Id.FullName} -Unique)
}
$binaryTask='ClaudeFreezer-Files-81C2'
function FindFreezerTask($taskId,$mark){
 $found=@(Get-ScheduledTask -ErrorAction Stop | Where-Object {$_.TaskPath -eq '\' -and $_.TaskName -eq $taskId})
 if(!$found.Count){return}
 if($found.Count -ne 1 -or $found[0].Description -ne $mark){throw ('Unrecognized task left untouched: '+$taskId)}
 $found[0]
}
function FileMonitor {
 $ErrorActionPreference='Stop'
 $sys=[Environment]::SystemDirectory
 $env:PSModulePath=$sys+'\WindowsPowerShell\v1.0\Modules'
 $env:Path=$sys+';'+(Split-Path $sys)
 $cfg=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\ClaudeFreezer81C2',$true)
 if(!$cfg -or $cfg.GetValue('FileGuard') -ne 'yes' -or $cfg.GetValue('Mode') -ne 'freeze'){return}
 $held=@{}
 $pattern='^Claude_\d+(?:\.\d+){3}_[a-z0-9]+_[a-z0-9.-]*_pzs8sxrjxfjjc$'
 function issue($s){$fail.Add($s)}
 function inspectFolder($dir){
  if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){issue ('Skipped link '+$dir.FullName);return}
  foreach($entry in $dir.GetFileSystemInfos()){
   if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){issue ('Skipped link '+$entry.FullName);continue}
   if($entry -is [IO.DirectoryInfo]){inspectFolder $entry;continue}
   if($entry.Extension -notmatch '^\.(exe|dll|com|ocx|node|cpl|scr|sys|drv|pyd|ps1|psm1|bat|cmd|js|jse|vbs|vbe|wsf|hta|msi|msp|asar)$'){continue}
   $file=$entry.FullName
   $seen[$file]=$true
   try{
    if($held.ContainsKey($file)){
     if($held[$file].Stamp -eq $entry.CreationTimeUtc.Ticks -and $held[$file].Size -eq $entry.Length){continue}
     $held[$file].Handle.Dispose()
     $held.Remove($file)
    }
    $handle=[IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Delete)
    $held[$file]=@{Handle=$handle;Stamp=$entry.CreationTimeUtc.Ticks;Size=$entry.Length}
    try{
     $probe=[IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
     $probe.Dispose()
     throw 'Read probe succeeded'
    }catch{
     if(($_.Exception.GetBaseException().HResult -band 65535) -ne 32){
      $handle.Dispose()
      $held.Remove($file)
      throw
     }
    }
   }catch{issue ($file+' / '+$_.Exception.GetBaseException().Message)}
  }
 }
 try{
  $cfg.SetValue('FileState','Starting')
  while($cfg.GetValue('FileGuard') -eq 'yes' -and $cfg.GetValue('Mode') -eq 'freeze'){
   $ticket=$cfg.GetValue('FileRequest','')
   $seen=@{}
   $fail=New-Object 'System.Collections.Generic.List[string]'
   $roots=@{}
   $parents=@{}
   $parents[([Environment]::GetFolderPath('ProgramFiles')+'\WindowsApps')]=$true
   try{
    $mt=[Type]::GetType('Windows.Management.Deployment.PackageManager, Windows.Management.Deployment, ContentType=WindowsRuntime',$true)
    $pm=$mt::new()
    foreach($pack in $pm.FindPackages()){
     if($pack.Id.FamilyName -ne 'Claude_pzs8sxrjxfjjc'){continue}
     $loc=[IO.DirectoryInfo]::new($pack.InstalledLocation.Path)
     if($loc.Name -match $pattern -and $loc.Parent.Name -eq 'WindowsApps'){$parents[$loc.Parent.FullName]=$true}
     else{issue ('Unexpected install location '+$loc.FullName)}
    }
   }catch{issue $_.Exception.Message}
   foreach($parent in $parents.Keys){
    try{
     $base=[IO.DirectoryInfo]::new($parent)
     if($base.Attributes -band [IO.FileAttributes]::ReparsePoint){issue ('Skipped link '+$parent);continue}
     foreach($build in $base.GetDirectories('Claude_*')){
      if($build.Name -notmatch $pattern){continue}
      if($build.Attributes -band [IO.FileAttributes]::ReparsePoint){issue ('Skipped link '+$build.FullName);continue}
      $app=[IO.DirectoryInfo]::new(($build.FullName+'\app'))
      if(!$app.Exists){issue ('Missing or inaccessible '+$app.FullName);continue}
      $roots[$app.FullName]=$true
      try{inspectFolder $app}catch{issue ($app.FullName+' / '+$_.Exception.Message)}
     }
    }catch{issue ($parent+' / '+$_.Exception.Message)}
   }
   if(!$seen.Count){issue 'No eligible Claude files found'}
   if(!$fail.Count){
    foreach($old in @($held.Keys)){if(!$seen.ContainsKey($old)){$held[$old].Handle.Dispose();$held.Remove($old)}}
   }
   $info=('{0} locked / {1} folders / {2} warnings' -f $held.Count,$roots.Count,$fail.Count)
   $nl=[Environment]::NewLine
   $details=$info+$nl+($roots.Keys -join $nl)+$nl+($fail -join $nl)+$nl+'Locked files'+$nl+(($held.Keys | Sort-Object) -join $nl)
   if($details.Length -gt 45000){$details=$details.Substring(0,44950)+$nl+'List truncated'}
   if($cfg.GetValue('FileList') -ne $details){$cfg.SetValue('FileList',$details)}
   $cfg.SetValue('FileSummary',$info)
   $cfg.SetValue('FileTime',[string][DateTime]::UtcNow.Ticks)
   if($fail.Count){$cfg.SetValue('FileState','Partial')}else{$cfg.SetValue('FileState','OK')}
   $cfg.SetValue('FileAck',$ticket)
   for($j=0;$j -lt 15;$j++){
    Start-Sleep -Seconds 1
    if($cfg.GetValue('FileGuard') -ne 'yes' -or $cfg.GetValue('Mode') -ne 'freeze' -or $cfg.GetValue('FileRequest','') -ne $ticket){break}
   }
  }
 }catch{
  $cfg.SetValue('FileSummary',$_.Exception.Message)
  $cfg.SetValue('FileState','Failed')
 }finally{
  foreach($slot in $held.Values){$slot.Handle.Dispose()}
  if($cfg.GetValue('FileState') -ne 'Failed'){$cfg.SetValue('FileState','Released')}
  $cfg.Close()
 }
}
function fileGuard($desired){
 if($desired -notin 'restore','freeze'){throw 'Unexpected file guard mode'}
 if($desired -ne 'restore' -and (val 'FileGuard') -ne 'yes'){throw 'File guard was not requested'}
 $old=FindFreezerTask $binaryTask ($tag+'Files')
 $cmd='-NoLogo -NoProfile -NonInteractive -Command '+[char]34+'& {'+(Get-Command FileMonitor).ScriptBlock.ToString()+'}'+[char]34
 if($desired -ne 'freeze'){
  if($old -and $old.State -in 'Running','Queued'){
   Stop-ScheduledTask -TaskName $binaryTask -TaskPath '\'
   for($i=0;$i -lt 30;$i++){
    Start-Sleep -Milliseconds 300
    $old=Get-ScheduledTask -TaskName $binaryTask -TaskPath '\'
    if($old.State -notin 'Running','Queued'){break}
   }
   if($old.State -in 'Running','Queued'){throw 'File guard is still running'}
   record 'File locks released' $binaryTask
  }
  if($old){
   Unregister-ScheduledTask -TaskName $binaryTask -TaskPath '\' -Confirm:$false
   record 'Scheduled tasks removed' ('\'+$binaryTask)
  }
  put 'FileState' 'Released'
  put 'FileList' ''
  put 'FileSummary' 'File locks released'
  return
 }
 $bin=$sys+'\WindowsPowerShell\v1.0\powershell.exe'
 if(!$old -or $old.Actions.Execute -ne $bin -or ($old.Actions.Arguments -replace '\r','') -ne ($cmd -replace '\r','') -or $old.State -eq 'Disabled'){
  if($old -and $old.State -in 'Running','Queued'){Stop-ScheduledTask -TaskName $binaryTask -TaskPath '\'}
  $a=New-ScheduledTaskAction -Execute $bin -Argument $cmd -WorkingDirectory $sys
  $trigger=New-ScheduledTaskTrigger -AtStartup
  $set=New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([timespan]::Zero) -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskName $binaryTask -TaskPath '\' -Action $a -Trigger $trigger -Settings $set -Description ($tag+'Files') -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
  if($old){record 'Scheduled tasks updated' ('\'+$binaryTask)}else{record 'Scheduled tasks created' ('\'+$binaryTask)}
  $old=$null
 }
 $request=[guid]::NewGuid().ToString()
 put 'FileRequest' $request
 if(!$old -or $old.State -ne 'Running'){Start-ScheduledTask -TaskName $binaryTask -TaskPath '\'}
 for($i=0;$i -lt 100;$i++){
  Start-Sleep -Milliseconds 300
  if((val 'FileAck') -eq $request){break}
 }
 if((val 'FileAck') -ne $request){throw ('File guard did not confirm: '+(val 'FileSummary'))}
 if($action -ne 'watch' -or $prior -ne 'freeze'){record 'File guard checks' (val 'FileSummary')}
 if((val 'FileState') -ne 'OK'){warn 'File guard incomplete. See Activity for paths.'}
}

function InsideClaude($path){
 return ($path -and $path -match '^[a-z]:\\(?:Program Files\\)?WindowsApps\\Claude_\d+(?:\.\d+){3}_[a-z0-9]+_[a-z0-9.-]*_pzs8sxrjxfjjc\\app\\.+\.exe$')
}
function processes {
 foreach($p in Get-Process){
  try{$image=$p.Path}catch{continue}
  if($mode -eq 'freeze'){
   if(InsideClaude $image){$p}
  }elseif($p.Name -eq 'Claude' -and $paths -contains $image){$p}
 }
}
function moduleCheck {
 foreach($proc in Get-Process){
  try{$mods=$proc.Modules}catch{continue}
  foreach($mod in $mods){
   if($mod.FileName -match '^[a-z]:\\(?:Program Files\\)?WindowsApps\\Claude_\d+(?:\.\d+){3}_[a-z0-9]+_[a-z0-9.-]*_pzs8sxrjxfjjc\\app\\.+\.(dll|ocx|node|pyd)$'){
    warn ('Already loaded in '+$proc.Name+' PID '+$proc.Id+' / '+$mod.FileName)
   }
  }
 }
}
function FindCoworkService {
 $v=Get-CimInstance Win32_Service -Filter 'Name=''CoworkVMService'''
 if($v -and ($paths -notcontains $v.PathName.Trim([char]34) -or $v.PathName.Trim([char]34) -notlike '*\app\resources\cowork-svc.exe')){throw 'Unknown service image. No service change made.'}
 $v
}
function ReadStart {
 $p=Get-ItemProperty -LiteralPath $serviceKey
 if($p.Start -isnot [int] -or $p.Start -notin 2,3,4 -or $p.ImagePath.Trim([char]34) -ne $v.PathName.Trim([char]34)){throw 'Cowork registry identity or Start mismatch'}
 return $p
}
function ConfigureStart($arg){
 $out=& ($sys+'\sc.exe') config $svc 'start=' $arg 2>&1
 $code=$LASTEXITCODE
 record 'Service configuration' ('sc.exe config '+$svc+' start= '+$arg+' / exit '+$code+' '+($out -join ' '))
 return $code
}
function ChangeStart {
 $arg=@{Auto='auto';Manual='demand';Disabled='disabled'}[$start]
 $want=@{Auto=2;Manual=3;Disabled=4}[$start]
 if(!$want){throw 'Unknown Cowork rollback mode'}
 $delay=$start -eq 'Auto' -and (val 'Delayed') -eq '1'
 if($delay){$arg='delayed-auto'}
 if($v.StartMode -eq $start -and $p.Start -eq $want -and ($start -ne 'Auto' -or [bool]$p.DelayedAutoStart -eq $delay)){return}
 $rc=ConfigureStart $arg
 if($rc -eq 0){
  if($start -eq 'Disabled' -and $p.Start -ne 4 -and (ReadStart).Start -eq 4){put 'ServiceFallback' 'yes'}
  return
 }
 if($rc -ne 5 -or $action -notin 'freeze','restore'){throw ('Cowork configuration failed / Win32 '+$rc)}
 $fresh=ReadStart
 if($fresh.Start -eq $want){return}
 if($fresh.Start -ne $p.Start){throw 'Concurrent Cowork startup change. Retry.'}
 if($action -eq 'restore' -and (val 'ServiceFallback') -ne 'yes'){
  if($recover -ne 'yes' -or $fresh.Start -ne 4 -or $start -notin 'Auto','Manual' -or $start -ne (val 'Original')){throw 'Cowork restore requires confirmed recovery. Use Unfreeze in the GUI.'}
  record 'Cowork recovery' ('Confirmed disabled startup -> '+$start)
 }
 $again=FindCoworkService
 if(!$again -or $again.PathName -ne $v.PathName -or (ReadStart).Start -ne $fresh.Start){throw 'Cowork changed during configuration. Retry.'}
 Set-ItemProperty -LiteralPath $serviceKey -Name Start -Value ([int]$want) -ErrorAction Stop
 if((ReadStart).Start -ne $want){throw 'Cowork Start write did not persist'}
 if($action -eq 'freeze'){put 'ServiceFallback' 'yes'}
 record 'Service registry fallback' ($serviceKey+'\Start   '+$p.Start+' -> '+$want+'   /   sc.exe access denied')
}
function applyService($mode){
 $v=FindCoworkService
 if(!$v){
  put 'Service' 'Absent'
  if($mode -eq 'restore' -and (val 'Original')){throw 'Cowork absent. Keeping rollback settings.'}
  return
 }
 if($mode -eq 'restore' -and !(val 'Original')){return}
 $serviceKey='HKLM:\SYSTEM\CurrentControlSet\Services\'+$svc
 $p=ReadStart
 if(!(val 'Original')){
  put 'Delayed' ([int]$p.DelayedAutoStart)
  put 'WasRunning' $v.State
  put 'Original' (@{2='Auto';3='Manual';4='Disabled'}[$p.Start])
 }
 $before=$v.StartMode+' / '+$v.State
 $start='Disabled'
 if($mode -eq 'restore'){$start=val 'Original'}
 if($mode -eq 'open' -and (val 'Cowork') -eq 'yes'){$start='Manual'}
 $run=$start -ne 'Disabled' -and ($mode -eq 'open' -or (val 'WasRunning') -eq 'Running')
 $priorErrors=$errors.Count
 protect {ChangeStart}
 protect {
  $obj=Get-Service -Name $svc
  if($run -and $obj.Status -ne 'Running'){
   $live=FindCoworkService
   if($errors.Count -ne $priorErrors -or !$live -or $live.StartMode -ne $start -or (ReadStart).Start -ne (@{Auto=2;Manual=3}[$start])){
    record 'Cowork start deferred' 'Waiting for verified startup mode.'
    return
   }
   Start-Service -Name $svc
   $obj.WaitForStatus('Running',[timespan]::FromSeconds(20))
  }
  if(!$run -and $obj.Status -ne 'Stopped'){
   if($obj.Status -ne 'StopPending'){$obj.Stop()}
   $obj.WaitForStatus('Stopped',[timespan]::FromSeconds(20))
  }
 }
 $v=FindCoworkService
 if(!$v){throw 'Cowork vanished during verification'}
 $after=$v.StartMode+' / '+$v.State
 put 'Service' $after
 $saved=(ReadStart).Start
 record 'Cowork verification' ($svc+'   '+$before+' -> '+$after+' / Start='+$saved+'   '+$v.PathName)
 if($saved -ne (@{Auto=2;Manual=3;Disabled=4}[$start])){warn ('Cowork saved startup mismatch. Expected '+$start)}
 elseif($v.StartMode -ne $start){warn ('Cowork startup saved as '+$start+' but Windows still reports '+$v.StartMode+'. Restart Windows and repeat the same action to verify.')}
 if(($run -and $v.State -ne 'Running') -or (!$run -and $v.State -ne 'Stopped')){warn ('Cowork runtime mismatch / '+$v.State)}
}
function ClaudeAllows($store){
 $rx='^[a-z]:\\(?:Program Files\\)?WindowsApps\\Claude_\d+(?:\.\d+){3}_[a-z0-9]+_[a-z0-9.-]*_pzs8sxrjxfjjc\\(?:(?!\.\.?\\)[^\\:*?]+\\)*[^\\:*?]+\.exe$'
 Get-NetFirewallApplicationFilter -PolicyStore $store | Where-Object {
  ([Environment]::ExpandEnvironmentVariables([string]$_.Program) -match $rx -or $paths -contains $_.Program) -or $_.Package -eq $family -or ($sid -like 'S-1-15-2-*' -and $_.Package -eq $sid)
 } | ForEach-Object {
  $f=$_
  $f | Get-NetFirewallRule | Where-Object {
   $_.Direction -eq 'Outbound' -and $_.Action -eq 'Allow' -and $_.Name -notlike ($tag+'*')
  } | ForEach-Object {
   [pscustomobject]@{Rule=$_;Key=('Out.'+$_.Name);Target=([string]$f.Program+'|'+$f.Package)}
  }
 }
}
function suspendAllows {
 put 'Outbound' 'Checking outbound rules...'
 foreach($item in ClaudeAllows 'PersistentStore'){
  if($item.Rule.Enabled -ne 'True'){continue}
  protect {
   $saved=val $item.Key
   if($saved -and $saved -ne $item.Target){throw 'Outbound rule target changed'}
   put $item.Key $item.Target
   $item.Rule | Disable-NetFirewallRule -Confirm:$false
   record 'Firewall outbound allows disabled' ($item.Rule.DisplayName+' ['+$item.Rule.Name+']   '+$item.Target)
   note ('Disabled outbound allow: '+$item.Target)
  }
 }
 $pending=@(ClaudeAllows 'ActiveStore' | Where-Object {$_.Rule.Enabled -eq 'True'}).Count
 $heldCount=@($r.GetValueNames() | Where-Object {$_ -like 'Out.*'}).Count
 put 'Outbound' ('Outbound allows   /   '+$heldCount+' saved   /   '+$pending+' still active')
 if($action -ne 'watch'){note (val 'Outbound')}
 if($pending){warn 'Active outbound allows remain. Check managed firewall policies.'}
}
function OwnedRule($rule){
 return ($rule.Group -eq $task -and $rule.Name -match '^ClaudeFreezer\.81C2\.(Inbound|Outbound)\.(Family|[1-9][0-9]*)(\.Repair2?)?$')
}
function BlockMatches($rule,$spec){
 if(!$rule -or !(OwnedRule $rule) -or $rule.Enabled -ne 'True' -or $rule.Action -ne 'Block' -or $rule.Direction -ne $spec[0] -or $rule.Profile -ne 'Any'){return $false}
 $app=$rule | Get-NetFirewallApplicationFilter
 if($spec[1] -like 'S-1-15-2-*'){
  if($app.Package -ne $spec[1] -or ($app.Program -and $app.Program -ne 'Any')){return $false}
 }elseif($app.Program -ne $spec[1] -or ($app.Package -and $app.Package -ne 'Any')){return $false}
 $port=$rule | Get-NetFirewallPortFilter
 $addr=$rule | Get-NetFirewallAddressFilter
 $serviceFilter=$rule | Get-NetFirewallServiceFilter
 foreach($field in $port.Protocol,$port.LocalPort,$port.RemotePort,$addr.LocalAddress,$addr.RemoteAddress,$serviceFilter.Service){
  if(($field -join ',') -ne 'Any'){return $false}
 }
 return $true
}
function AddBlock($id,$spec){
 $opt=@{Name=$id;DisplayName=$id;Group=$task;Direction=$spec[0];Action='Block';Enabled='True';Profile='Any';PolicyStore='PersistentStore'}
 if($spec[1] -like 'S-1-15-2-*'){$opt.Package=$spec[1]}else{$opt.Program=$spec[1]}
 New-NetFirewallRule @opt | Out-Null
 $new=Get-NetFirewallRule -PolicyStore PersistentStore -Name $id
 if(!(BlockMatches $new $spec)){throw ('Created block failed validation: '+$id)}
}
function ReadBlocks($store){
 $map=@{}
 $allRules=Get-NetFirewallRule -PolicyStore $store | Where-Object {$_.Name -like ($tag+'*') -or $_.DisplayName -like ($tag+'*')}
 foreach($rule in $allRules){
  if(!(OwnedRule $rule)){
   if($store -eq 'PersistentStore' -and $action -ne 'watch' -and !$seenUnknown.ContainsKey($rule.Name)){$seenUnknown[$rule.Name]=$true;record 'Unverified names left alone' ($rule.DisplayName+' ['+$rule.Name+']')}
   continue
  }
  if($map.ContainsKey($rule.Name)){
   if($map[$rule.Name].InstanceID -ne $rule.InstanceID){throw ('Ambiguous internal ID: '+$rule.Name)}
   continue
  }
  $map[$rule.Name]=$rule
 }
 return $map
}
function firewall($block){
 $seenUnknown=@{}
 $want=@{}
 if($block){
  if(!$paths.Count -or $paths.Count -ne (2*$all.Count) -or $sid -notmatch '^S-1-15-2-([0-9]+-){6}[0-9]+$'){throw 'Incomplete package inventory. Previous blocks preserved.'}
  if(@(Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object {$_.Enabled -ne 'True'}).Count){warn 'A firewall profile is disabled'}
  foreach($dir in 'Inbound','Outbound'){
   $i=0
   foreach($path in $paths){
    $i++
    $want[($tag+$dir+'.'+$i)]=@($dir,$path)
   }
   $want[($tag+$dir+'.Family')]=@($dir,$sid)
  }
 }
 $localMap=ReadBlocks 'PersistentStore'
 $scratch=@{}
 foreach($id in ($want.Keys | Sort-Object)){
  $spec=$want[$id]
  $rule=$localMap[$id]
  $info=$id+'   '+$spec[1]
  if(!$rule){
   AddBlock $id $spec
   record 'Firewall blocks created' $info
  }elseif(BlockMatches $rule $spec){
   if($action -ne 'watch'){record 'Firewall blocks reused' $info}
  }else{
   $tmp=$id+'.Repair'
   if($localMap[$tmp] -and !(BlockMatches $localMap[$tmp] $spec)){
    $tmp=$id+'.Repair2'
   }
   if(!$localMap[$tmp]){
    AddBlock $tmp $spec
    $scratch[$tmp]=$true
    record 'Temporary safety blocks created' ($tmp+'   '+$spec[1])
   }
   $liveTemp=Get-NetFirewallRule -PolicyStore ActiveStore -Name $tmp
   if(!(BlockMatches $liveTemp $spec)){throw ('Temporary block could not be verified. Kept '+$id)}
   $rule | Remove-NetFirewallRule -Confirm:$false
   AddBlock $id $spec
   record 'Firewall blocks repaired' $info
  }
 }
 $live=ReadBlocks 'ActiveStore'
 foreach($id in $want.Keys){
  if(!(BlockMatches $live[$id] $want[$id])){throw ('Missing or changed active block: '+$id+'. Surplus blocks retained.')}
 }
 $after=ReadBlocks 'PersistentStore'
 foreach($id in $want.Keys){
  if(!(BlockMatches $after[$id] $want[$id])){throw ('Saved block mismatch: '+$id)}
 }
 foreach($id in $after.Keys){
  if($want.ContainsKey($id)){continue}
  $rule=$after[$id]
  $filter=$rule | Get-NetFirewallApplicationFilter
  $category='Orphaned blocks deleted'
  if(!$block -and $action -ne 'repair'){$category='Firewall blocks deleted'}
  elseif($scratch.ContainsKey($id)){$category='Temporary safety blocks removed'}
  else{
   foreach($spec in $want.Values){
    if($rule.Direction -eq $spec[0] -and ($filter.Program -eq $spec[1] -or $filter.Package -eq $spec[1])){$category='Duplicate blocks deleted';break}
   }
  }
  $rule | Remove-NetFirewallRule -Confirm:$false
  record $category ($id+'   '+$filter.Program+'   '+$filter.Package)
  note ('Deleted '+$id)
 }
 if($after.Count -ne $want.Count -or $action -eq 'repair' -or !$block){
  foreach($store in 'PersistentStore','ActiveStore'){
   $final=ReadBlocks $store
   if($final.Count -ne $want.Count){throw ('Unexpected remaining rules in '+$store)}
   foreach($id in $want.Keys){
    if(!(BlockMatches $final[$id] $want[$id])){throw ('Final check failed: '+$id)}
   }
  }
 }
 if($action -ne 'watch'){record 'Firewall integrity checks passed' ('Saved and active stores   /   '+$want.Count+' verified Freezer blocks')}
}
function packages($block){
 if($block -and (!$all.Count -or !$paths.Count)){throw 'No Claude package found'}
 $flagType=[Type]::GetType('Windows.Management.Deployment.PackageStatus, Windows.Management.Deployment, ContentType=WindowsRuntime',$true)
 $flag=$flagType::Disabled
 foreach($pkg in $all){
  protect {
   $id=$pkg.Id.FullName
   $name='Owned.'+$id
   if($block -and !$pkg.Status.Disabled){
    $manager.SetPackageStatus($id,$flag)
    put $name '1'
    record 'Windows packages disabled' $id
   }
   if(!$block -and (val $name)){
    if($pkg.Status.Disabled){$manager.ClearPackageStatus($id,$flag);record 'Windows packages enabled' $id;note ('Enabled '+$id)}
   }
  }
 }
 $verified=@(packlist)
 if($block -and !$verified.Count){warn 'No packages available for verification'}
 if($block){
  foreach($initial in $all){
   if($initial.Id.FullName -notin @($verified | ForEach-Object {$_.Id.FullName})){warn 'Package changed during freeze. Run Freeze again.';break}
  }
 }
 foreach($pkg in $verified){
  $name='Owned.'+$pkg.Id.FullName
  if($block -and !$pkg.Status.Disabled){warn 'Windows did not disable the package'}
  if(!$block -and $pkg.Status.Disabled -and ($action -ne 'restore' -or (val $name))){warn 'Package remains disabled'}
  if(!$block -and !$pkg.Status.Disabled){$r.DeleteValue($name,$false)}
 }
}
try {
 if($action -eq 'watch' -and (val 'Guard') -ne 'yes'){exit 0}
 $lock=[Threading.Mutex]::new($false,'Global\ClaudeFreezer81C2')
 try{$held=$lock.WaitOne(30000)}catch [Threading.AbandonedMutexException]{$held=$true}
 if(!$held){throw 'Another operation is busy. Retry shortly.'}
 try {
  $mode=$action
  $prior=val 'Mode'
  $now=[DateTime]::UtcNow
  if($action -eq 'watch' -and (val 'Guard') -ne 'yes'){exit 0}
  if($action -ne 'watch'){put 'ReportOwner' ''}
  if($action -eq 'open' -and $guard -ne 'yes'){throw 'Enable the watcher for timed access'}
  if($action -eq 'stop'){
   put 'Report' ''
   & $configureGuards
   if($prior -eq 'open'){
    put 'Until' '0'
    record 'Timer cancelled' 'Access remains open. Freeze manually when finished.'
   }
   if(!$errors.Count){record 'Background checks' 'Both Freezer tasks absent. No file locks requested.'}
   report
   if($errors.Count){exit 2}
   exit 0
  }
  if($action -eq 'repair'){
   put 'RepairResult' 'Working'
   put 'Report' ''
   note 'Requested firewall scan and repair'
  }elseif($action -ne 'watch'){
   put 'Result' 'Working'
   put 'Receipt' ''
   put 'Report' ''
   note ('Requested '+$action)
   if($action -ne 'restore'){put 'Sid' $sid}
   if($action -ne 'open'){& $configureGuards}
  }
  if($action -ne 'repair'){$sid=val 'Sid'}
  $boot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('yyyyMMddHHmmss')
  $all=@()
  try{
   $managerType=[Type]::GetType('Windows.Management.Deployment.PackageManager, Windows.Management.Deployment, ContentType=WindowsRuntime',$true)
   $manager=$managerType::new()
   $all=@(packlist)
  }catch{warn $_.Exception.Message}
  $paths=New-Object 'System.Collections.Generic.List[string]'
  foreach($pkg in $all){
   protect {
    $folder=$pkg.InstalledLocation.Path
    if(!$folder -or (Split-Path $folder -Leaf) -ne $pkg.Id.FullName){throw 'Package location unavailable'}
    $paths.Add($folder+'\app\Claude.exe')
    $paths.Add($folder+'\app\resources\cowork-svc.exe')
   }
  }
  $builds=($all | ForEach-Object {$_.Id.FullName}) -join ', '
  if($builds -and $builds -ne (val 'Builds')){
   note ('Build detected: '+$builds)
   put 'Builds' $builds
  }
  if($action -eq 'repair'){
   if($prior -eq 'freeze'){
    protect {firewall $true}
    protect {suspendAllows}
   }elseif($prior -in 'open','restore'){
    protect {& $restoreAllows}
    protect {firewall $false}
   }else{
    $seenUnknown=@{}
    $unknown=ReadBlocks 'PersistentStore'
    record 'Inventory only' ('No saved mode. Found '+$unknown.Count+' owned blocks. Use Freeze or Unfreeze to choose a mode.')
   }
   report
   if($errors.Count){put 'RepairResult' 'Partial';exit 2}
   put 'RepairResult' 'OK'
   exit 0
  }
  if($action -eq 'watch'){
   $mode=val 'Mode'
   if($mode -eq 'open'){
    $active=@(processes).Count
    if($active){put 'Seen' 'yes'}
    if($boot -ne (val 'Boot') -or $now.Ticks -ge [long](val 'Until') -or (!$active -and ((val 'Seen') -eq 'yes' -or $now.Ticks -gt [long](val 'Grace')))){
     $mode='freeze'
     note 'Session ended. Reapplying freeze.'
    }else{
     if((val 'Cowork') -ne 'yes'){protect {applyService 'open'}}
     if($errors.Count){throw ($errors -join ' | ')}
     report
     put 'Heartbeat' ([DateTime]::UtcNow.Ticks);put 'Last' (Get-Date -Format 'MM-dd HH:mm:ss');exit 0}
   }
   if($mode -ne 'freeze'){exit 0}
  }
  if($action -eq 'open'){
   if(!$all.Count -or $errors.Count){throw 'Package inventory failed. No unlock attempted.'}
   & $configureGuards
   if($errors.Count -or (val 'Guard') -ne 'yes'){throw 'Timed access aborted. Check guard settings.'}
   put 'Boot' $boot
   put 'Cowork' $cowork
   put 'Until' ($now.AddMinutes([int]$length).Ticks)
   put 'Grace' ($now.AddMinutes(4).Ticks)
   put 'Seen' 'no'
   
  }
  put 'Mode' $mode
  if($mode -eq 'freeze'){
   if($paths.Count){protect {firewall $true}}else{warn 'No verified paths. Existing rules retained.'}
   protect {suspendAllows}
   protect {applyService $mode}
   foreach($p in processes){
    protect {
     if($p.HasExited){return}
     $image=$p.Path
     if(!$p.HasExited -and $p.MainWindowHandle){[void]$p.CloseMainWindow();[void]$p.WaitForExit(3000)}
     if(!$p.HasExited -and $p.Path -eq $image -and (InsideClaude $image)){$p.Kill();[void]$p.WaitForExit(4000)}
     if($p.HasExited){record 'Processes closed' ($image+'   PID '+$p.Id)}
    }
   }
   protect {packages $true}
   if((val 'FileGuard') -eq 'yes'){
    protect {fileGuard 'freeze'}
   }elseif($action -ne 'watch'){record 'File guard off' 'No continuous file locks or file task.'}
   protect {moduleCheck}
   if(@(processes).Count){warn 'Claude processes still running'}
  }else{
   protect {packages $false}
   protect {applyService $mode}
   protect {& $restoreAllows}
   protect {firewall $false}
   if($mode -eq 'restore'){protect {& $verifyCleanup}}
  }
  put 'Heartbeat' ([DateTime]::UtcNow.Ticks);put 'Last' (Get-Date -Format 'MM-dd HH:mm:ss')
  if($errors.Count){
   $msg=$errors -join ' | '
   if($msg -ne (val 'Error')){note $msg}
   put 'Error' $msg
   put 'Result' 'Partial'
   report
   exit 2
  }
  if($action -ne 'watch' -or (val 'Result') -ne 'OK' -or $mode -ne $prior){note ('Applied '+$mode)}
  if($mode -eq 'restore'){
   foreach($k in @($r.GetValueNames())){if($k -like 'Owned.*' -or $k -in 'Original','WasRunning','Delayed','ServiceFallback'){$r.DeleteValue($k,$false)}}
  }
  put 'Error' ''
  if($action -ne 'watch'){put 'RepairResult' 'OK'}
  report
  put 'Result' 'OK'
 }finally{$lock.ReleaseMutex();$lock.Dispose()}
}catch{
 if($action -eq 'stop' -or (val 'GuardResult') -eq 'Working'){put 'GuardResult' 'Partial'}
 if($action -eq 'stop'){warn $_.Exception.Message;report;exit 3}
 if($action -eq 'repair'){warn $_.Exception.Message;report;put 'RepairResult' 'Partial';exit 3}
 put 'Error' $_.Exception.Message
 put 'Result' 'Partial'
 note $_.Exception.Message
 warn $_.Exception.Message
 report
 exit 3
}

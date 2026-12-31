$install={
 $old=FindFreezerTask $task $tag
 if($old -and $old.Description -ne $tag){throw 'Guard name already in use'}
 if($source.Contains([char]34)){throw 'Unexpected quote in task source'}
 $argsText='-NoLogo -NoProfile -NonInteractive -Command "& {'+$source+'}"'
 if($argsText.Length -gt 31500){throw 'Guard exceeds task command limit'}
 $a=New-ScheduledTaskAction -Execute ($sys+'\WindowsPowerShell\v1.0\powershell.exe') -Argument $argsText -WorkingDirectory $sys
 $repeat=New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Minutes 2) -RepetitionDuration (New-TimeSpan -Days 3650)
 $start=New-ScheduledTaskTrigger -AtStartup
 $opts=New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 2) -MultipleInstances IgnoreNew
 Register-ScheduledTask -TaskName $task -TaskPath '\' -Action $a -Trigger @($start,$repeat) -Settings $opts -Description $tag -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
 if($old){record 'Scheduled tasks updated' ('\'+$task+'   SYSTEM / boot and every 2 min')}
 else{record 'Scheduled tasks created' ('\'+$task+'   SYSTEM / boot and every 2 min')}
}

$verifyCleanup={
 $local=@(Get-NetFirewallRule -PolicyStore PersistentStore | Where-Object {OwnedRule $_})
 $activeRules=@(Get-NetFirewallRule -PolicyStore ActiveStore | Where-Object {OwnedRule $_})
 $tasks=@(Get-ScheduledTask | Where-Object {$_.TaskPath -eq '\' -and (($_.TaskName -eq $task -and $_.Description -eq $tag) -or ($_.TaskName -eq $binaryTask -and $_.Description -eq ($tag+'Files')))})
 $blocked=@(packlist | Where-Object {$_.Status.Disabled -and (val ('Owned.'+$_.Id.FullName))})
 $receipt='Remaining Freezer items: '+$local.Count+' saved rules, '+$activeRules.Count+' active rules, '+$tasks.Count+' tasks, '+$blocked.Count+' package blocks.'
 note $receipt
 put 'Receipt' $receipt
 if($local.Count -or $activeRules.Count -or $tasks.Count -or $blocked.Count){warn 'Cleanup incomplete. Review Activity and retry Unfreeze.'}
 $v=FindCoworkService
 $original=val 'Original'
 if($v -and $original){
  if($v.StartMode -ne $original){warn 'Original service startup mode was not restored'}
  if($original -eq 'Auto'){
   $delay=(Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\'+$svc)).DelayedAutoStart
   if([int]$delay -ne [int](val 'Delayed')){warn 'Service delay mismatch'}
  }
  $wantRun=($original -ne 'Disabled' -and (val 'WasRunning') -eq 'Running')
  if(($wantRun -and $v.State -ne 'Running') -or (!$wantRun -and $v.State -ne 'Stopped')){warn 'Service state mismatch'}
  note ('Cowork after cleanup: '+$v.StartMode+' / '+$v.State)
 }
}

$restoreAllows={
 put 'Outbound' 'Restoring outbound rules...'
 $savedKeys=@($r.GetValueNames() | Where-Object {$_ -like 'Out.*'})
 $matches=@(ClaudeAllows 'PersistentStore')
 foreach($item in $matches){
  if($savedKeys -notcontains $item.Key){continue}
  protect {
   if((val $item.Key) -ne $item.Target){throw ('Changed target, skipped '+$item.Key)}
   if($item.Rule.Enabled -eq 'False'){
    $item.Rule | Enable-NetFirewallRule -Confirm:$false
    record 'Firewall outbound allows restored' ($item.Rule.DisplayName+' ['+$item.Rule.Name+']   '+$item.Target)
    note ('Restored outbound allow: '+$item.Target)
   }
  }
 }
 $after=@(ClaudeAllows 'PersistentStore')
 $allNames=@(Get-NetFirewallRule -PolicyStore PersistentStore | ForEach-Object {$_.Name})
 $restored=0
 $gone=0
 foreach($k in $savedKeys){
  $target=val $k
  if(@($after | Where-Object {$_.Key -eq $k -and $_.Target -eq $target -and $_.Rule.Enabled -eq 'True'}).Count){
   $restored++
   $r.DeleteValue($k,$false)
  }elseif($allNames -notcontains $k.Substring(4)){
   $gone++
   note ('Rule already removed externally, skipped '+$k)
   $r.DeleteValue($k,$false)
  }else{warn ('Could not verify original allow: '+$k)}
 }
 $left=$savedKeys.Count-$restored-$gone
 $summary='Outbound allows   /   '+$restored+' restored   /   '+$gone+' removed externally   /   '+$left+' pending'
 put 'Outbound' $summary
 note $summary
}

# Interactive configuration is never part of the scheduled command.
$configureGuards={
 if($action -eq 'open' -and $guard -ne 'yes'){throw 'Temporary access needs explicit watcher consent.'}
 if($action -in 'stop','restore'){$guard='no';$fileOpt='no'}
 put 'GuardResult' 'Working'
 # Prevent queued runs of previous versions from re-enabling either task.
 put 'Guard' 'no'
 if($fileOpt -ne 'yes' -or $action -eq 'open'){put 'FileGuard' 'no'}
 if($guard -ne 'yes'){
  protect {
   $oldWatch=FindFreezerTask $task $tag
   if($oldWatch){
    if($oldWatch.State -in 'Running','Queued'){Stop-ScheduledTask -TaskName $task -TaskPath '\'}
    Unregister-ScheduledTask -TaskName $task -TaskPath '\' -Confirm:$false
    record 'Scheduled tasks removed' ('\'+$task)
   }
   if(FindFreezerTask $task $tag){throw 'Watcher removal could not be verified'}
  }
 }
 if($fileOpt -ne 'yes' -or $action -eq 'open'){
  protect {
   fileGuard 'restore'
   if(FindFreezerTask $binaryTask ($tag+'Files')){throw 'File guard removal could not be verified'}
  }
 }
 if($guard -eq 'yes'){
  & $install
  $registered=FindFreezerTask $task $tag
  if(!$registered -or $registered.State -eq 'Disabled'){throw 'The watcher could not be verified'}
  put 'Guard' 'yes'
 }
 if($fileOpt -eq 'yes'){put 'FileGuard' 'yes'}
 if($errors.Count){put 'GuardResult' 'Partial'}else{
  put 'GuardResult' 'OK'
  if($action -ne 'stop'){record 'Guard selection' ('Update watcher = '+$guard+' / file guard on freeze = '+$fileOpt)}
 }
}

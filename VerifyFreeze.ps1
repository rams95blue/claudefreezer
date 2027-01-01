# Read-only independent check. No launches or firewall or service changes.
$ErrorActionPreference='Stop'
$cfg=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\ClaudeFreezer81C2')
if(!$cfg){throw 'No Freezer settings found'}
'Mode: '+$cfg.GetValue('Mode')
'Update watcher preference: '+$cfg.GetValue('Guard','unknown')
'File guard preference: '+$cfg.GetValue('FileGuard','unknown or legacy')
$cow=Get-CimInstance Win32_Service -Filter 'Name=''CoworkVMService'''
if($cow){
 $saved=Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\CoworkVMService'
 'Cowork live / '+$cow.State+' / '+$cow.StartMode+' / '+$cow.PathName
 'Cowork saved Start='+$saved.Start+' (2 automatic, 3 manual, 4 disabled)'
 'Cowork rollback / '+$cfg.GetValue('Original','none')+' / '+$cfg.GetValue('WasRunning','none')
 if($cfg.GetValue('Mode') -eq 'freeze' -and ($cow.State -ne 'Stopped' -or $cow.StartMode -ne 'Disabled' -or $saved.Start -ne 4)){Write-Warning 'Cowork freeze unconfirmed'}
}else{'Cowork service absent'}
$tasks=@(Get-ScheduledTask | Where-Object {$_.TaskPath -eq '\' -and $_.TaskName -in 'ClaudeFreezer-Guard-81C2','ClaudeFreezer-Files-81C2'})
'Freezer task names present: '+$tasks.Count
foreach($job in $tasks){$job.TaskName+' / '+$job.State+' / '+$job.Description}
'File guard status: '+$cfg.GetValue('FileState')+' / '+$cfg.GetValue('FileSummary')
if($cfg.GetValue('FileGuard','') -ne 'yes' -or $cfg.GetValue('Mode') -ne 'freeze'){
 'Continuous locks are not requested for the current mode. Skipping file probes.'
 return
}
$roots=@{}
$roots[([Environment]::GetFolderPath('ProgramFiles')+'\WindowsApps')]=$true
Get-AppxPackage -AllUsers -Name Claude | Where-Object {$_.PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc'} | ForEach-Object {
 $roots[(Split-Path $_.InstallLocation -Parent)]=$true
}
$counts=@{Denied=0;Readable=0;Unknown=0}
function InspectTree($folder){
 if($folder.Attributes -band [IO.FileAttributes]::ReparsePoint){$counts.Unknown++;'SKIP '+$folder.FullName; return}
 foreach($item in $folder.GetFileSystemInfos()){
  if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){$counts.Unknown++;'SKIP '+$item.FullName;continue}
  if($item -is [IO.DirectoryInfo]){InspectTree $item;continue}
  if($item.Extension -notmatch '^\.(exe|dll)$'){continue}
  try{
   $stream=[IO.File]::Open($item.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
   $stream.Dispose()
   $counts.Readable++
   'READABLE '+$item.FullName
  }catch{
   if(($_.Exception.GetBaseException().HResult -band 65535) -eq 32){$counts.Denied++}
   else{$counts.Unknown++; 'UNKNOWN '+$item.FullName+' / '+$_.Exception.Message}
  }
 }
}
foreach($root in $roots.Keys){
 $dir=[IO.DirectoryInfo]::new($root)
 if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){$counts.Unknown++;'SKIP '+$root;continue}
 foreach($build in $dir.GetDirectories('Claude_*')){
  if($build.Name -notmatch '^Claude_\d+(?:\.\d+){3}_[a-z0-9]+_[a-z0-9.-]*_pzs8sxrjxfjjc$'){continue}
  if($build.Attributes -band [IO.FileAttributes]::ReparsePoint){$counts.Unknown++;'SKIP '+$build.FullName;continue}
  'CHECK '+$build.FullName
  try{InspectTree ([IO.DirectoryInfo]::new(($build.FullName+'\app')))}catch{$counts.Unknown++;$_.Exception.Message}
 }
}
$counts
'Read probe only. A sharing violation does not certify execution prevention.'

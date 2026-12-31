# Non-administrative mock test. Uses in-memory settings and no Windows tasks.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '..\src\install.ps1')
$task='MockWatcher'
$binaryTask='MockFile'
$tag='Test'
function put($k,$v){$settings[$k]=$v}
function record($category,$detail){}
function protect($op){& $op}
function FindFreezerTask($name,$mark){if($name -eq $task -and $test.Watch){[pscustomobject]@{State='Ready'}}}
function Unregister-ScheduledTask($TaskName,$TaskPath,$Confirm){$test.Watch=$false}
function Stop-ScheduledTask($TaskName,$TaskPath){throw 'Unexpected call'}
function fileGuard($mode){if($mode -ne 'restore'){throw 'Unexpected file operation'};$test.Files=$false}
$install={$test.Watch=$true}
$count=0
foreach($action in 'stop','restore','freeze','open'){
 foreach($guard in 'yes','no'){
  foreach($fileOpt in 'yes','no'){
   foreach($prior in $true,$false){
    $test=@{Watch=$prior;Files=$prior}
    $errors=@()
    $settings=@{}
    $invalid=$action -eq 'open' -and $guard -eq 'no'
    try{& $configureGuards}catch{
     if($invalid -and $_.Exception.Message -like 'Temporary access needs*'){$count++;continue}
     throw
    }
    if($invalid){throw 'Timed access should have been rejected'}
    $clear=$action -in 'stop','restore'
    if($test.Watch -ne (!$clear -and $guard -eq 'yes')){throw 'Watcher mismatch'}
    if(($settings.FileGuard -eq 'yes') -ne (!$clear -and $fileOpt -eq 'yes')){throw 'File opt-in mismatch'}
    if(($clear -or $action -eq 'open' -or $fileOpt -eq 'no') -and $test.Files){throw 'File task remained'}
    $count++
   }
  }
 }
}
"$count guard combinations passed"

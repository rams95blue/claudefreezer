# In-memory service tests. No service or registry access.
$ErrorActionPreference='Stop'
$s=Get-Content -Raw (Join-Path $PSScriptRoot '../src/engine.ps1')
[void][scriptblock]::Create($s)
. ([scriptblock]::Create($s.Substring($s.IndexOf('function FindCoworkService'),$s.IndexOf('function ClaudeAllows')-$s.IndexOf('function FindCoworkService'))))
$svc='CoworkVMService'
$paths=@('C:\Program Files\WindowsApps\Claude_20.12914.0.0_x64__pzs8sxrjxfjjc\app\resources\cowork-svc.exe')
function Get-CimInstance { $mock.PSObject.Copy() }
function Get-ItemProperty { $reg.PSObject.Copy() }
function Set-ItemProperty($LiteralPath,$Name,$Value,$ErrorAction){
 if($LiteralPath -ne 'HKLM:\SYSTEM\CurrentControlSet\Services\CoworkVMService' -or $Name -ne 'Start'){throw 'wrong target'}
 if($deny){throw 'registry denied'}
 $reg.Start=$Value
}
function put($k,$v){$settings[$k]=$v}
function val($k){$settings[$k]}
function record($category,$detail){}
function warn($msg){$issues.Add($msg)}
function protect($b){try{& $b}catch{warn $_.Exception.Message}}
function ConfigureStart($arg){
 if($code){return $code}
 $mock.StartMode=$start
 $reg.Start=$want
 return 0
}
function Get-Service {
 $o=[pscustomobject]@{Status=$mock.State}
 $o|Add-Member ScriptMethod Stop {$mock.State='Stopped'}
 $o|Add-Member ScriptMethod WaitForStatus {}
 $o
}
function Start-Service {$mock.State='Running'}
function reset {
 $script:mock=[pscustomobject]@{StartMode='Auto';State='Running';PathName=$paths[0]}
 $script:reg=[pscustomobject]@{Start=2;ImagePath=$paths[0];DelayedAutoStart=1}
 $script:settings=@{}
 $script:issues=[System.Collections.Generic.List[string]]::new()
 $script:errors=$script:issues;$script:recover='no'
 $script:code=5
 $script:deny=$false
 $script:action='freeze'
}
function check($condition){if(!$condition){throw ('Failed at '+$MyInvocation.ScriptLineNumber+' '+($issues -join ' / '))}}
reset
applyService freeze
check ($reg.Start -eq 4 -and $mock.State -eq 'Stopped' -and $issues.Count -eq 1 -and $issues[0] -like '*Restart Windows*')
$issues.Clear()
$action='restore'
applyService restore
check ($reg.Start -eq 2 -and $mock.State -eq 'Running' -and !$issues.Count)
reset
$deny=$true
applyService freeze
check ($mock.State -eq 'Stopped' -and $reg.Start -eq 2 -and $issues.Contains('registry denied'))
reset
$code=87
applyService freeze
check ($reg.Start -eq 2 -and $mock.State -eq 'Stopped' -and $issues.Count)
reset
$action='watch'
applyService freeze
check ($reg.Start -eq 2 -and $issues.Count)
reset
$code=0
applyService freeze
applyService freeze
check ($reg.Start -eq 4 -and $settings.Original -eq 'Auto' -and !$issues.Count)
$action='restore'
applyService restore
check ($reg.Start -eq 2 -and $mock.State -eq 'Running' -and !$issues.Count)
reset
$mock.PathName='C:\other.exe'
protect {applyService freeze}
check ($issues.Count -and $mock.State -eq 'Running' -and $reg.Start -eq 2)
function legacy {
 reset
 $mock.StartMode='Disabled'
 $mock.State='Stopped'
 $reg.Start=4
 $reg.DelayedAutoStart=0
 $settings.Original='Auto'
 $settings.WasRunning='Running'
 $settings.Delayed='0'
 $script:action='restore'
}
legacy
applyService restore
check ($reg.Start -eq 4 -and $mock.State -eq 'Stopped' -and $issues.Count)
legacy
$recover='yes'
applyService restore
check ($reg.Start -eq 2 -and $mock.State -eq 'Stopped' -and $issues[0] -like '*Restart Windows*')
$mock.StartMode='Auto'
$recover='no'
$issues.Clear()
applyService restore
check ($mock.State -eq 'Running' -and !$issues.Count)
legacy
$recover='yes'
$deny=$true
applyService restore
check ($reg.Start -eq 4 -and $mock.State -eq 'Stopped' -and $issues.Contains('registry denied'))
legacy
$recover='yes'
$mock.State='Running'
applyService restore
check ($mock.State -eq 'Running' -and $reg.Start -eq 2)
legacy
$recover='yes'
$reg.Start=3
applyService restore
check ($reg.Start -eq 3 -and $mock.State -eq 'Stopped' -and $issues.Count)
legacy
$recover='yes'
$settings.Original='Manual'
applyService restore
check ($reg.Start -eq 3 -and $mock.State -eq 'Stopped')
reset
$code=0
applyService freeze
check ($settings.ServiceFallback -eq 'yes')
'Service simulations passed'

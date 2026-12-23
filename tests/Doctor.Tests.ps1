# Run in a fresh powershell.exe process. Never call a real AppX mutation.
. "$PSScriptRoot\..\Doctor.ps1"
$passed = 0
function Check($ok, $name) {
    if (!$ok) { throw "FAILED: $name" }
    $script:passed++
    "ok $script:passed - $name"
}
function Expect-Error([scriptblock]$Body, $pattern) {
    try { & $Body | Out-Null } catch { return ($_.Exception.Message -match $pattern) }
    return $false
}
function EventFixture($version, $id=400, $op=4, $suffix='x64__2p2nqsd0c76g0') {
    [xml]$xml = @"
<Event><System><EventID>$id</EventID></System><EventData>
<Data Name="DeploymentOperation">$op</Data>
<Data Name="PackageFullName">OpenAI.Codex_$($version)_$suffix</Data>
<Data Name="ErrorCode">0x80073cf9</Data>
<Data Name="SummaryError">private-user 错误 0x800700e9 0x800700E9</Data>
</EventData></Event>
"@
    Convert-DeploymentEvent $xml 'X64'
}
$old = [pscustomobject]@{Version='1.2.9.0'; Architecture='X64'; Publisher='Test'; Status='Ok'}
$stage = EventFixture '1.2.10.0'
$failed = EventFixture '1.2.11.0' 404
Check ($stage.Kind -eq 'Stage') 'stage operation'
Check ((EventFixture '1.2.10.0' 400 6).Kind -eq 'Register') 'register operation'
Check (($failed.Codes -join ',') -ceq '0x80073CF9,0x800700E9') 'nested codes, localized message, deduplication'
Check (!$((EventFixture '1.2.10.0' 400 4 'arm64__2p2nqsd0c76g0'))) 'reject other architecture'
Check (!$((EventFixture '1.2.10.0' 400 4 'x64__unknown'))) 'reject other publisher'
Check (!(Find-Target $old @($failed))) 'failure is not a stage'
Check (!(Find-Target $old @((EventFixture '1.2.9.0')))) 'no same-version registration'
Check ((Find-Target $old @($stage,$failed,(EventFixture '1.2.8.0'))) -eq [version]'1.2.10.0') 'numeric ordering'
Check (Expect-Error { Get-VerifiedManifest $old '1.2.8.0' } 'older') 'downgrade blocked'

function LogFixture($id,$key,$fields) {
    $record = [pscustomobject]@{Id=$id; ActivityId=$key; Fields=$fields}
    $record | Add-Member ScriptMethod ToXml {
        $entries = foreach ($name in $this.Fields.Keys) {
            '<Data Name="{0}">{1}</Data>' -f $name,$this.Fields[$name]
        }
        "<Event><System><EventID>$($this.Id)</EventID></System><EventData>$entries</EventData></Event>"
    } -PassThru
}
$logs = @(
    LogFixture 404 'a' @{PackageFullName='OpenAI.Codex_1.2.10.0_x64__2p2nqsd0c76g0';ErrorCode='0x80073D02'}
    LogFixture 638 'a' @{runningAppsList='OpenAI.Codex_2p2nqsd0c76g0!App'}
    LogFixture 9650 'a' @{String1='CodexSandboxService.OpenAI.Codex';ErrorCode='0x0'}
    LogFixture 603 'b' @{Flags='64';Path='AppxManifest.xml';DeploymentOperation='6'}
    LogFixture 603 'a' @{Flags='18496';Path=$family;DeploymentOperation='20'}
)
$joined = Join-DeploymentHistory $logs 'x64'
Check (($joined.Signals -join '/') -eq 'family request/target shutdown requested/sandbox service stopped/app still running') 'correlate only matching activities in time order'
$logs[0].ActivityId=''
Check (!(Join-DeploymentHistory $logs 'x64').Signals.Count) 'missing activity ID never matches'
$logs[0].ActivityId='b'
Check (((Join-DeploymentHistory $logs 'x64').Signals -join '/') -eq 'manifest request/target shutdown requested') 'distinguish registration path'
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$apps = Join-Path $work 'WindowsApps'
$old | Add-Member NoteProperty InstallLocation (Join-Path $apps 'old')
$folder = Join-Path $apps 'OpenAI.Codex_1.2.10.0_x64__2p2nqsd0c76g0'
$file = Join-Path $folder 'AppxManifest.xml'
[void][IO.Directory]::CreateDirectory($folder)
try {
    Check (Expect-Error { Get-VerifiedManifest $old $stage.Version } '.') 'missing manifest'
    $template = '<Package xmlns="urn:fixture"><Identity Name="OpenAI.Codex" ProcessorArchitecture="x64" Publisher="{0}" Version="1.2.10.0"/></Package>'
    [IO.File]::WriteAllText($file, ($template -f 'Wrong'))
    Check (Expect-Error { Get-VerifiedManifest $old $stage.Version } 'mismatch') 'publisher mismatch'
    [IO.File]::WriteAllText($file, ($template -f 'Test'))
    Check ((Get-VerifiedManifest $old $stage.Version) -eq $file) 'matching manifest'

    function Get-Activity { 'mock activity' }
    function Get-History { $stage; $failed }
    function Get-CurrentPackage { $script:current }
    function Read-Host { $script:answers.Dequeue() }
    function Add-AppxPackage {
        param($Path,[switch]$Register,[switch]$DisableDevelopmentMode,[switch]$ForceTargetApplicationShutdown,$ErrorAction)
        if ($Path -ne $file -or !$Register -or !$DisableDevelopmentMode) { throw 'unexpected arguments' }
        $script:calls += [bool]$ForceTargetApplicationShutdown
        if (!$ForceTargetApplicationShutdown -and $script:failure) { throw $script:failure }
        if (!$script:stuck) { $script:current = [pscustomobject]@{Version='1.2.10.0';Status='Ok'} }
    }
    function Reset-Fixture($reply, $failureCode='') {
        $script:current=$old
        $script:answers=[Collections.Queue]::new([object[]]$reply)
        $script:calls=@()
        $script:failure=$failureCode
        $script:stuck=$false
    }
    Reset-Fixture @()
    $report = Start-Doctor report | Out-String
    Start-Doctor diagnose | Out-Null
    Check (!$calls.Count -and $report -notmatch 'private-user') 'read-only report excludes raw messages'
    Reset-Fixture @('N')
    Start-Doctor menu | Out-Null
    Check (!$calls.Count) 'cancel before repair'
    Reset-Fixture @('Y')
    Start-Doctor repair | Out-Null
    Check (($calls -join ',') -eq 'False') 'normal success without forced shutdown'
    Reset-Fixture @('Y','force') '0x80073D02'
    Check ((Expect-Error { Start-Doctor repair } 'cancelled') -and $calls.Count -eq 1) 'no implicit consent'
    Reset-Fixture @('Y','FORCE') '0x80073CF9'
    Check ((Expect-Error { Start-Doctor repair } '0x80073CF9') -and $calls.Count -eq 1) 'generic failure never forces'
    foreach ($code in '0x80073D02','0x800700e9') {
        Reset-Fixture @('Y','FORCE') $code
        Start-Doctor repair | Out-Null
        Check (($calls -join ',') -eq 'False,True') "target-only retry after $code"
    }
    Reset-Fixture @('Y')
    $script:stuck=$true
    Check (Expect-Error { Start-Doctor repair } 'did not advance') 'verify final state'
} finally {
    [IO.File]::Delete($file)
    foreach ($dir in $folder,$apps,$work) { [IO.Directory]::Delete($dir) }
}
"$passed checks passed"

#Requires -Version 5.1
[CmdletBinding()]
param([ValidateSet('diagnose','report','repair','menu')][string]$Action='diagnose')

$ErrorActionPreference = 'Stop'
$family = 'OpenAI.Codex_2p2nqsd0c76g0'
$logName = 'Microsoft-Windows-AppXDeploymentServer/Operational'

function Get-CurrentPackage {
    $items = @(Get-AppxPackage -Name OpenAI.Codex | Where-Object PackageFamilyName -eq $family)
    if ($items.Count -ne 1) { throw 'Expected one OpenAI.Codex Store package for this user.' }
    $p = $items[0]
    if ($p.SignatureKind -ne 'Store' -or $p.IsDevelopmentMode -or $p.Status -ne 'Ok') {
        throw 'Expected a healthy Store-signed package. Check Microsoft Store for updates.'
    }
    return $p
}

function Convert-DeploymentEvent($EventXml, $Architecture) {
    # Structured fields avoid matching a package mentioned only inside another app's error.
    $data = @{}
    foreach ($field in $EventXml.Event.EventData.Data) { $data[$field.Name] = $field.InnerText }
    $pattern = '^OpenAI\.Codex_(\d+\.\d+\.\d+\.\d+)_' + [regex]::Escape($Architecture) + '__2p2nqsd0c76g0$'
    if ($data.PackageFullName -notmatch $pattern) { return }
    $version = [version]$Matches[1]
    $kind = switch ("$($EventXml.Event.System.EventID)/$($data.DeploymentOperation)") {
        '400/4' { 'Stage' }
        '400/6' { 'Register' }
        default {
            if ($EventXml.Event.System.EventID -ne 404) { return }
            'Failure'
        }
    }
    $codes = @([regex]::Matches("$($data.ErrorCode) $($data.SummaryError)", '(?i)\b0x[89a-f][0-9a-f]{7}\b') |
        ForEach-Object { '0x' + $_.Value.Substring(2).ToUpperInvariant() } | Select-Object -Unique)
    [pscustomobject]@{ Version=$version; Kind=$kind; Codes=$codes }
}

function Get-DeploymentSignal($EventXml) {
    # Only return fixed labels, never process paths, account IDs or raw messages.
    $data = @{}
    foreach ($field in $EventXml.Event.EventData.Data) { $data[$field.Name] = $field.InnerText }
    switch ([int]$EventXml.Event.System.EventID) {
        603 {
            if ($data.DeploymentOperation -eq '20' -and $data.Path -eq $family) { 'family request' }
            if ($data.DeploymentOperation -eq '6' -and $data.Path -match 'AppxManifest\.xml') { 'manifest request' }
            if ($data.Flags -match '^\d+$' -and ([long]$data.Flags -band 64)) { 'target shutdown requested' }
        }
        9650 {
            if ($data.String1 -eq 'CodexSandboxService.OpenAI.Codex' -and $data.ErrorCode -match '^(0x)?0+$') {
                'sandbox service stopped'
            }
        }
        638 {
            if ($data.runningAppsList -like "*$family!App*") { 'app still running' }
        }
    }
}

function Join-DeploymentHistory($Events, $Architecture) {
    $signals = @{}
    $rows = foreach ($event in $Events) {
        $key = [string]$event.ActivityId
        $xml = [xml]$event.ToXml()
        if ($event.Id -in 400,404) {
            $row = Convert-DeploymentEvent $xml $Architecture
            if ($row) { [pscustomobject]@{ Key=$key; Record=$row } }
        } elseif ($key -and $key -ne [string][guid]::Empty) {
            $signals[$key] = @(Get-DeploymentSignal $xml) + @($signals[$key])
        }
    }
    foreach ($item in $rows) {
        $labels = @($signals[$item.Key] | Where-Object { $_ } | Select-Object -Unique)
        $item.Record | Add-Member NoteProperty Signals $labels -PassThru
    }
}

function Get-History($Package) {
    $filter = @{LogName=$logName; Id=400,404,603,638,9650; StartTime=(Get-Date).AddDays(-14)}
    try {
        $events = Get-WinEvent -FilterHashtable $filter -MaxEvents 3000 -ErrorAction Stop
        Join-DeploymentHistory $events ([string]$Package.Architecture)
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
    }
}

function Find-Target($Package, $History) {
    # A failed deployment alone does not prove a package was staged.
    $History | Where-Object { $_.Kind -eq 'Stage' -and $_.Version -gt [version]$Package.Version } |
        Sort-Object Version -Descending | Select-Object -First 1 -ExpandProperty Version
}

function Get-VerifiedManifest($Package, [version]$Version) {
    if ($Version -le [version]$Package.Version) { throw 'Refusing an older or equal version.' }
    $arch = ([string]$Package.Architecture).ToLowerInvariant()
    if ($arch -notin 'x64','arm64','x86') { throw 'Unsupported architecture.' }
    $parent = Split-Path -Parent $Package.InstallLocation
    if ((Split-Path -Leaf $parent) -ne 'WindowsApps') { throw 'Unexpected install folder.' }
    $dir = Join-Path $parent "OpenAI.Codex_${Version}_${arch}__2p2nqsd0c76g0"
    $file = Join-Path $dir 'AppxManifest.xml'
    foreach ($path in $dir,$file) {
        $entry = Get-Item -LiteralPath $path -Force
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected link.' }
    }
    $identity = ([xml][IO.File]::ReadAllText($file)).Package.Identity
    if ($identity.Name -cne 'OpenAI.Codex' -or $identity.Publisher -cne $Package.Publisher -or
        $identity.ProcessorArchitecture -ne $arch -or [version]$identity.Version -ne $Version) {
        throw 'Staged package identity mismatch.'
    }
    return $file
}

function Get-Activity($Package) {
    $prefix = $Package.InstallLocation.TrimEnd('\') + '\'
    $processes = @(Get-Process | Where-Object {
        $_.Path -and $_.Path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)
    })
    $service = Get-Service -Name 'CodexSandboxService.OpenAI.Codex' -ErrorAction SilentlyContinue
    $state = if ($service) { [string]$service.Status } else { 'Unknown' }
    "Visible package processes: $($processes.Count) | Sandbox service: $state"
}

function Write-Summary($Package, $History, $Target) {
    '# Codex Windows Update Doctor 0.1.0'
    ''
    "Windows build $([Environment]::OSVersion.Version.Build) | OpenAI.Codex $($Package.Version) ($($Package.Architecture))"
    Get-Activity $Package
    if ($Target) {
        "Newer Stage event: $Target (manifest checked at repair time)"
    } else {
        'No newer Stage event found. Nothing to repair from this history.'
    }
    ''
    'Recent deployment events (newest first, up to 14 days):'
    foreach ($row in ($History | Select-Object -First 12)) {
        $line = "- $($row.Version) $($row.Kind) $($row.Codes -join ' ')".TrimEnd()
        if ($row.Signals) { $line += " [$($row.Signals -join ', ')]" }
        $line
    }
    if ($Target) {
        $failures = @($History | Where-Object { $_.Version -eq $Target -and $_.Kind -eq 'Failure' })
        if ($failures.Codes -contains '0x80073D02' -or $failures.Codes -contains '0x800700E9') {
            'Windows reported an app in use for this update. Save work and quit the app before retrying.'
        } elseif ($failures.Count) {
            'Deployment failed. The error codes do not establish a lock.'
        }
    }
}

function Invoke-Registration([version]$Target, [switch]$ForceTarget) {
    $current = Get-CurrentPackage
    $manifest = Get-VerifiedManifest $current $Target
    $options = @{Path=$manifest; Register=$true; DisableDevelopmentMode=$true; ErrorAction='Stop'}
    if ($ForceTarget) { $options.ForceTargetApplicationShutdown = $true }
    Add-AppxPackage @options
    $after = Get-CurrentPackage
    if ([version]$after.Version -lt $Target) { throw 'Version did not advance. Check Microsoft Store.' }
    "Verified registered version: $($after.Version) ($($after.Status))"
}

function Start-Doctor($Mode) {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) {
        throw 'Run with 64-bit Windows PowerShell 5.1 (powershell.exe).'
    }
    $current = Get-CurrentPackage
    $history = @(Get-History $current)
    $target = Find-Target $current $history
    Write-Summary $current $history $target
    if (!$target -or $Mode -notin 'menu','repair') { return }

    $null = Get-VerifiedManifest $current $target
    Write-Host 'Save work and exit ChatGPT first. / 请先保存工作并退出 ChatGPT。'
    if ((Read-Host "Register $target now? Type Y to proceed / 输入 Y 尝试注册，回车取消") -ne 'Y') { return }
    try { Invoke-Registration $target }
    catch {
        $detail = "$($_.Exception.Message) $($_.FullyQualifiedErrorId) $($_.ErrorDetails.Message)"
        if ($detail -notmatch '\b0x80073D02\b|\b0x800700E9\b') { throw }
        Write-Warning 'Package in use. FORCE may close ChatGPT and interrupt tasks. Unsaved work may be lost.'
        Write-Warning '强制更新可能关闭 ChatGPT、中断任务并丢失未保存的工作。'
        if ((Read-Host 'Type FORCE to retry / 输入 FORCE 强制重试，回车取消') -cne 'FORCE') {
            throw 'Retry cancelled. No forced shutdown requested.'
        }
        Invoke-Registration $target -ForceTarget
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try { Start-Doctor $Action }
    catch { Write-Error -Message $_.Exception.Message -ErrorAction Continue; exit 1 }
}

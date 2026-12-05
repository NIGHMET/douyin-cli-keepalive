#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Show how long the douyin-open-cli login has left, and whether keepalive is running.

.PARAMETER CliPath
    Path to douyin-open-cli. Auto-detected when omitted.
#>
[CmdletBinding()]
param([string]$CliPath)

$ErrorActionPreference = 'Continue'

. (Join-Path $PSScriptRoot 'CliCommon.ps1')

$StateFile = Join-Path $script:RepoRoot 'state/keepalive-state.json'
$LogDir    = Join-Path $script:RepoRoot 'logs'

$Exe = Resolve-CliPath -Explicit $CliPath

$status = (Invoke-Cli -Exe $Exe -Arguments @('auth', 'status')).Json

if ($null -eq $status -or -not $status.ok) {
    Write-Host 'Could not read auth status. Is the CLI working?' -ForegroundColor Red
    exit 1
}

$d = $status.data
$loggedIn = [bool]$d.logged_in

Write-Host ''
Write-Host '  Douyin CLI login' -ForegroundColor Cyan
Write-Host ('  {0,-15} {1}' -f 'status', $d.credential_status) -ForegroundColor $(if ($loggedIn) { 'Green' } else { 'Red' })
Write-Host ('  {0,-15} {1}' -f 'expires', $d.expires_at)

if ($d.expires_at) {
    try {
        $exp = [datetime]::Parse([string]$d.expires_at)
        $left = $exp - (Get-Date)
        $c = if ($left.TotalHours -lt 0) { 'Red' } elseif ($left.TotalHours -lt 1) { 'Yellow' } else { 'Green' }
        $remaining = if ($left.TotalSeconds -lt 0) { 'expired' }
            elseif ($left.Days -gt 0) { $left.ToString('d\.hh\:mm\:ss') }
            else { $left.ToString('hh\:mm\:ss') }
        Write-Host ('  {0,-15} {1}' -f 'remaining', $remaining) -ForegroundColor $c
    } catch { }
}

if (-not $loggedIn) {
    Write-Host ''
    Write-Host '  Re-scan needed:  douyin-open-cli auth login' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '  Keepalive' -ForegroundColor Cyan

if ($script:OnWindows) {
    $task = Get-ScheduledTask -TaskName 'DouyinCliKeepalive' -ErrorAction SilentlyContinue
    if ($task) {
        $info = Get-ScheduledTaskInfo -TaskName 'DouyinCliKeepalive'
        Write-Host ('  {0,-15} {1}' -f 'task', $task.State)

        # A freshly registered task reports LastRunTime as year 1 / 1999 and a
        # large LastTaskResult until its first execution. Do not present that as
        # a failure.
        $neverRan = ($info.LastRunTime.Year -le 1999)
        if ($neverRan) {
            Write-Host ('  {0,-15} {1}' -f 'last run', 'not yet')
        } else {
            $resText = if ($info.LastTaskResult -eq 0) { 'ok' } else { "exit $($info.LastTaskResult)" }
            Write-Host ('  {0,-15} {1}  ({2})' -f 'last run', $info.LastRunTime, $resText) `
                -ForegroundColor $(if ($info.LastTaskResult -eq 0) { 'Gray' } else { 'Red' })
        }

        if ($info.NextRunTime.Year -gt 1999) {
            Write-Host ('  {0,-15} {1}' -f 'next run', $info.NextRunTime)
        }
        Write-Host ('  {0,-15} {1}' -f 'interpreter', (Split-Path -Leaf $task.Actions[0].Execute))
    } else {
        Write-Host '  Scheduled task not registered. Run: ./scripts/install.ps1' -ForegroundColor Yellow
    }
} else {
    $cron = @(& crontab -l 2>$null)
    $legacyTarget = ' -NoProfile -File "{0}" -Quiet >> "{1}" 2>&1' -f
        (Join-Path $PSScriptRoot 'keepalive.ps1'), (Join-Path $script:RepoRoot 'logs/cron.log')
    $entry = $cron | Where-Object {
        $_ -notmatch '^\s*#' -and ($_.EndsWith(' # managed by douyin-cli-keepalive') -or $_.EndsWith($legacyTarget))
    } | Select-Object -First 1
    if ($entry) {
        Write-Host '  Keepalive cron entry present.'
    } else {
        Write-Host '  No cron entry. Run: ./scripts/install.ps1' -ForegroundColor Yellow
    }
}

if (Test-Path $StateFile) {
    try {
        $s = Get-Content $StateFile -Raw | ConvertFrom-Json
        Write-Host ('  {0,-15} {1}' -f 'renewals', $s.renew_count)
        Write-Host ('  {0,-15} {1}' -f 'tracking since', $s.first_seen)
    } catch { }
}

$log = Get-ChildItem $LogDir -Filter 'keepalive-*.log' -ErrorAction SilentlyContinue |
       Sort-Object LastWriteTime | Select-Object -Last 1
if ($log) {
    Write-Host ''
    Write-Host '  Recent log' -ForegroundColor Cyan
    Get-Content $log.FullName -Tail 8 | ForEach-Object { Write-Host "  $_" }
}
Write-Host ''

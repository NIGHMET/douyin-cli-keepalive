#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Run an authenticated CLI check and record any observed credential renewal.

.DESCRIPTION
    An authenticated video list request lets the installed CLI handle its own
    credentials. The script checks status before and after the request. Whether
    a credential can be renewed depends on the CLI and the platform.

.PARAMETER IntervalHours
    Check interval in hours for loop mode. Default 4.

.PARAMETER Loop
    Stay resident instead of running once. A scheduled task / cron entry is more
    reliable; use this for ad-hoc testing only.

.PARAMETER Quiet
    Suppress console output. The log file is always written.

.PARAMETER CliPath
    Path to douyin-open-cli. Auto-detected when omitted.

.EXAMPLE
    ./scripts/keepalive.ps1

.EXAMPLE
    ./scripts/keepalive.ps1 -IntervalHours 3 -Quiet

.NOTES
    Exit code 0 means the CLI reports a valid credential after the check.
    A non-zero code indicates a failed check. See the log for the next step.
#>
[CmdletBinding()]
param(
    [ValidateRange(0.25, 168)]
    [double]$IntervalHours = 4,
    [switch]$Loop,
    [switch]$Quiet,
    [string]$CliPath
)

$ErrorActionPreference = 'Continue'
Set-StrictMode -Version 3.0

. (Join-Path $PSScriptRoot 'CliCommon.ps1')

$LogDir    = Join-Path $script:RepoRoot 'logs'
$StateDir  = Join-Path $script:RepoRoot 'state'
$LogFile   = Join-Path $LogDir  ('keepalive-{0}.log' -f (Get-Date -Format 'yyyyMM'))
$StateFile = Join-Path $StateDir 'keepalive-state.json'

foreach ($d in @($LogDir, $StateDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
}

$Exe = Resolve-CliPath -Explicit $CliPath

# Credential backend: deliberately leave DOUYIN_OPEN_CLI_AUTH_DIR alone. Setting
# it switches the CLI to a separate plain-text credential set, which means a new
# QR scan and unencrypted tokens on disk.
if ($env:DOUYIN_OPEN_CLI_AUTH_DIR) {
    Write-Host 'warning: DOUYIN_OPEN_CLI_AUTH_DIR is set; using that credential set instead of the default backend' -ForegroundColor Yellow
}

function Write-Log {
    param([string]$Level, [string]$Message)

    $line = '{0} [{1,-5}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Utf8Log -Path $LogFile -Line $line

    if (-not $Quiet) {
        $color = switch ($Level.Trim()) {
            'FATAL' { 'Red' }
            'ERROR' { 'Red' }
            'WARN'  { 'Yellow' }
            'RENEW' { 'Green' }
            default { 'Gray' }
        }
        Write-Host $line -ForegroundColor $color
    }
}

function Get-TokenState {
    $r = Invoke-Cli -Exe $Exe -Arguments @('auth', 'status')
    if ($null -eq $r.Json -or -not $r.Json.ok) { return $null }
    return $r.Json.data
}

function Invoke-Keepalive {
    $before = Get-TokenState
    if ($null -eq $before) {
        Write-Log 'ERROR' 'Could not parse `auth status`. The CLI output format may have changed.'
        return $false
    }

    if ((-not $before.logged_in) -and $before.credential_status -eq 'missing') {
        Write-Log 'FATAL' 'No local credentials. Scan once: douyin-open-cli auth login'
        return $false
    }

    # Cheapest call that forces the refresh path when the token has expired.
    $poke = Invoke-Cli -Exe $Exe -Arguments @('video', 'list', '--count', '1')

    $after = Get-TokenState
    if ($null -eq $after) {
        Write-Log 'ERROR' 'Could not parse `auth status` after renewal.'
        return $false
    }


    if (-not $after.logged_in) {
        Write-Log 'FATAL' 'The CLI no longer reports a valid session. Check auth status before signing in again.'
        return $false
    }


    if ($null -ne $poke.Json -and -not $poke.Json.ok) {
        $errCode = $null
        if ($poke.Json.PSObject.Properties.Name -contains 'error' -and $poke.Json.error) {
            $errCode = $poke.Json.error.code
        }

        if ($errCode -in @('AUTH_REQUIRED', 'AUTH_REFRESH_FAILED')) {
            Write-Log 'FATAL' "Renewal rejected ($errCode). Scan a QR code again."
            return $false
        }

        # An endpoint being retired or a bad argument does not mean the login is
        # broken. The token state above is the source of truth.
        Write-Log 'WARN' 'The authenticated check returned an error, but the CLI still reports a valid session.'
    }

    $observedRenewal = $before.credential_status -eq 'expired' -and $after.credential_status -eq 'valid'
    $beforeExpiry = [datetimeoffset]::MinValue
    $afterExpiry = [datetimeoffset]::MinValue
    $beforeExpiryField = $before.PSObject.Properties['expires_at']
    if ($beforeExpiryField -and [datetimeoffset]::TryParse([string]$beforeExpiryField.Value, [ref]$beforeExpiry) -and
            [datetimeoffset]::TryParse([string]$after.expires_at, [ref]$afterExpiry)) {
        $observedRenewal = $observedRenewal -or $afterExpiry -gt $beforeExpiry
    }

    $level = if ($observedRenewal) { 'RENEW' } else { 'OK' }
    Write-Log $level ('{0} -> {1}; reported expiry {2}' -f
        $before.credential_status, $after.credential_status, (Format-Expiry $after.expires_at))

    $prev = $null
    if (Test-Path $StateFile) {
        try { $prev = Get-Content $StateFile -Raw | ConvertFrom-Json } catch { }
    }

    $previousCount = 0
    if ($prev -and $prev.PSObject.Properties['renew_count']) {
        $null = [int]::TryParse([string]$prev.renew_count, [ref]$previousCount)
    }
    $firstSeen = if ($prev -and $prev.PSObject.Properties['first_seen'] -and $prev.first_seen) {
        $prev.first_seen
    } else {
        (Get-Date).ToString('o')
    }

    $state = [ordered]@{
        last_run         = (Get-Date).ToString('o')
        last_status      = [string]$after.credential_status
        expires_at       = [string]$after.expires_at
        interval_hours   = $IntervalHours
        consecutive_fail = 0
        first_seen       = $firstSeen
        renew_count      = $previousCount + [int]$observedRenewal
    }

    $state | ConvertTo-Json -Depth 4 | Set-Content -Path $StateFile -Encoding UTF8
    return $true
}

if ($Loop) {
    Write-Log 'INFO' "Resident check every $IntervalHours h. Ctrl+C to stop."
    while ($true) {
        $null = Invoke-Keepalive
        Start-Sleep -Seconds ([int]($IntervalHours * 3600))
    }
}
else {
    $ok = Invoke-Keepalive
    exit $(if ($ok) { 0 } else { 1 })
}

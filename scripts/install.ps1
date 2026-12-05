#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Register the keepalive job: a Windows scheduled task, or a cron entry elsewhere.

.DESCRIPTION
    Windows: registers a Scheduled Task at the chosen interval and at logon.
    Linux/macOS: installs a cron entry that runs on clock-hour boundaries.

    The interpreter is picked as PowerShell 7 (pwsh) when available and Windows
    PowerShell 5.1 otherwise. PowerShell 7 is preferred because 5.1 reads BOM-less
    UTF-8 scripts as the system ANSI code page, which breaks non-ASCII content.

.PARAMETER IntervalHours
    Check interval in hours. Default 4. Windows accepts 0.25 through 5.75.
    Linux and macOS accept whole numbers from 1 through 5.

.PARAMETER Uninstall
    Remove the scheduled task / cron entry and stop keeping the login alive.

.PARAMETER Force
    Overwrite an existing registration.

.EXAMPLE
    ./scripts/install.ps1

.EXAMPLE
    ./scripts/install.ps1 -IntervalHours 3

.EXAMPLE
    ./scripts/install.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [ValidateRange(0.25, 5.75)]
    [double]$IntervalHours = 4,
    [switch]$Uninstall,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'CliCommon.ps1')

$TaskName  = 'DouyinCliKeepalive'
$Keepalive = Join-Path $PSScriptRoot 'keepalive.ps1'
$CronLog   = Join-Path $script:RepoRoot 'logs/cron.log'
$CronMarker = ' # managed by douyin-cli-keepalive'
$LegacyCronPattern = '^0 \*/[0-9]+ \* \* \* "[^"]+" -NoProfile -File "' +
    [regex]::Escape($Keepalive) + '" -Quiet >> "' + [regex]::Escape($CronLog) + '" 2>&1$'

function Get-PreferredInterpreter {
    # PowerShell 7 first: 5.1 mangles non-ASCII scripts without a BOM.
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwsh) { return $pwsh.Source }

    $candidates = @(
        'C:\Program Files\PowerShell\7\pwsh.exe',
        'C:\Program Files\PowerShell\7-preview\pwsh.exe'
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }

    $ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path $ps51) {
        Write-Warning 'PowerShell 7 not found; falling back to Windows PowerShell 5.1. Install pwsh 7 to avoid encoding problems.'
        return $ps51
    }

    throw 'No PowerShell interpreter found.'
}

function Get-CurrentCrontab {
    $PSNativeCommandUseErrorActionPreference = $false
    $previousLocale = $env:LC_ALL
    try {
        $env:LC_ALL = 'C'
        $lines = @(& crontab -l 2>&1)
        $code = $LASTEXITCODE
    } finally {
        $env:LC_ALL = $previousLocale
    }

    if ($code -eq 0) {
        $lines | ForEach-Object { [string]$_ }
        return
    }
    if ($code -eq 1 -and $lines.Count -eq 1 -and
            [string]$lines[0] -match '^(?:crontab:\s*)?no crontab for .+$') { return }
    throw "Could not read the current crontab (exit $code)."
}

function Test-KeepaliveCronLine {
    param([string]$Line)
    if ($Line -match '^\s*#') { return $false }
    return $Line.EndsWith($CronMarker, [System.StringComparison]::Ordinal) -or
        $Line -cmatch $LegacyCronPattern
}

function Set-CurrentCrontab {
    param([string[]]$Lines)
    $PSNativeCommandUseErrorActionPreference = $false
    ($Lines -join "`n") | & crontab -
    if ($LASTEXITCODE -ne 0) { throw "Could not write the crontab (exit $LASTEXITCODE)." }
}

function ConvertTo-CronArgument {
    param([string]$Value)
    if ($Value -match '[\r\n]') { throw 'Cron paths cannot contain line breaks.' }
    return "'" + $Value.Replace("'", "'`"'`"'").Replace('%', '\%') + "'"
}

# ---------------------------------------------------------------------------
# Uninstall
# ---------------------------------------------------------------------------
if ($Uninstall) {
    if ($script:OnWindows) {
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($task) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
            Write-Host "Removed scheduled task '$TaskName'." -ForegroundColor Green
        } else {
            Write-Host "Scheduled task '$TaskName' was not registered." -ForegroundColor Yellow
        }
    } else {
        $current = @(Get-CurrentCrontab)
        $kept = @($current | Where-Object { -not (Test-KeepaliveCronLine $_) })
        if ($kept.Count -ne $current.Count) {
            Set-CurrentCrontab $kept
            Write-Host 'Removed keepalive cron entry.' -ForegroundColor Green
        } else {
            Write-Host 'No keepalive cron entry found.' -ForegroundColor Yellow
        }
    }
    exit 0
}

# ---------------------------------------------------------------------------
# Preflight: the CLI has to exist and auth status has to parse.
# ---------------------------------------------------------------------------
if (-not $script:OnWindows -and ($IntervalHours -lt 1 -or $IntervalHours -gt 5 -or
        $IntervalHours -ne [math]::Truncate($IntervalHours))) {
    throw 'Linux/macOS cron requires -IntervalHours to be a whole number from 1 through 5.'
}
$intervalArgument = $IntervalHours.ToString([System.Globalization.CultureInfo]::InvariantCulture)
$exe = Resolve-CliPath
Write-Host "CLI         : $exe"

$interpForDisplay = if ($script:OnWindows) {
    Get-PreferredInterpreter
} else {
    $p = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($p) { $p.Source } else { 'pwsh (not found)' }
}
Write-Host "Interpreter : $interpForDisplay"

$probe = Invoke-Cli -Exe $exe -Arguments @('auth', 'status')
if ($null -eq $probe.Json -or -not $probe.Json.ok) {
    throw 'Could not read auth status. Check that the CLI is available and try again.'
}
if (-not $probe.Json.data.logged_in) {
    Write-Warning 'Not logged in yet. Scan once now, then re-run this installer:'
    Write-Host "  $exe auth login" -ForegroundColor Yellow
    exit 1
}
Write-Host ("Login     : OK (expires {0})" -f (Format-Expiry $probe.Json.data.expires_at))

# ---------------------------------------------------------------------------
# Register
# ---------------------------------------------------------------------------
if ($script:OnWindows) {
    $existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($existing -and -not $Force) {
        Write-Host "Task '$TaskName' already exists. Re-run with -Force to rewrite it." -ForegroundColor Yellow
    } else {
        $interp = Get-PreferredInterpreter
        $action  = New-ScheduledTaskAction -Execute $interp `
            -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Quiet -IntervalHours {1} -CliPath "{2}"' -f
                $Keepalive, $intervalArgument, $exe)

        # A repetition trigger plus an at-logon trigger: the timer alone would
        # miss the window while the machine is asleep or powered off.
        $timer = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) `
            -RepetitionInterval ([TimeSpan]::FromHours($IntervalHours)) `
            -RepetitionDuration (New-TimeSpan -Days 3650)
        $logon = New-ScheduledTaskTrigger -AtLogOn

        $settings = New-ScheduledTaskSettingsSet `
            -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
            -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
        $settings.Hidden = $true

        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $timer, $logon `
            -Settings $settings -Force `
            -Description 'Periodically check the douyin-open-cli login' | Out-Null

        Write-Host "Registered scheduled task '$TaskName' via $interp, every $IntervalHours h + at logon." -ForegroundColor Green
        Write-Host 'Run a first pass now:' -ForegroundColor Cyan
        & $interp -NoProfile -ExecutionPolicy Bypass -File $Keepalive -IntervalHours $intervalArgument -CliPath $exe
        if ($LASTEXITCODE -ne 0) { throw "Task was registered, but the first check failed (exit $LASTEXITCODE)." }
    }
} else {
    $interp = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
    if (-not $interp) { throw 'pwsh 7 is required on Linux/macOS.' }

    $current = @(Get-CurrentCrontab)
    $kept = @($current | Where-Object { -not (Test-KeepaliveCronLine $_) })
    if ($kept.Count -ne $current.Count -and -not $Force) {
        Write-Host 'Keepalive cron entry already exists. Re-run with -Force to rewrite it.' -ForegroundColor Yellow
        exit 0
    }

    $line = '0 */{0} * * * {1} -NoProfile -File {2} -Quiet -IntervalHours {0} -CliPath {3} >> {4} 2>&1{5}' -f
        $intervalArgument, (ConvertTo-CronArgument $interp), (ConvertTo-CronArgument $Keepalive),
        (ConvertTo-CronArgument $exe), (ConvertTo-CronArgument $CronLog), $CronMarker

    # The shell opens the log before launching PowerShell.
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $CronLog) | Out-Null
    Set-CurrentCrontab ($kept + $line)

    Write-Host 'Installed cron entry:' -ForegroundColor Green
    Write-Host "  $line"
}

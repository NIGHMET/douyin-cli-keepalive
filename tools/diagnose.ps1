# CLI Login Keepalive — login status diagnostics.
[CmdletBinding()]
param([string]$CliPath)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/CliCommon.ps1')

try {
    $exe = Resolve-CliPath -Explicit $CliPath 3>$null
    $result = Invoke-Cli -Exe $exe -Arguments @('auth', 'status')
    if ($null -eq $result.Json -or $result.ExitCode -ne 0) {
        throw 'Invalid CLI status response'
    }
    $data = $result.Json.data
    if ($data.logged_in -isnot [bool]) {
        throw 'Unrecognized login status'
    }
} catch {
    Write-Host 'Could not read login status. Check the douyin-open-cli installation and try again.' -ForegroundColor Red
    exit 1
}

$knownStatuses = @('valid', 'expired', 'missing')
$reportedStatus = $data.PSObject.Properties['credential_status']
$status = 'unknown'
if ($null -ne $reportedStatus -and $reportedStatus.Value -is [string]) {
    $status = $reportedStatus.Value.ToLowerInvariant()
    if ($status -cnotin $knownStatuses) { $status = 'unknown' }
}

$reportedExpiry = $data.PSObject.Properties['expires_at']
$expiry = 'unknown'
if ($null -ne $reportedExpiry) {
    $parsed = [DateTimeOffset]::MinValue
    $value = $reportedExpiry.Value
    if ($value -is [DateTime]) {
        $parsed = [DateTimeOffset]$value
    } elseif ($value -is [DateTimeOffset]) {
        $parsed = $value
    } elseif ($value -is [string] -and $value -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?(?:Z|[+-]\d{2}:\d{2})$') {
        [void][DateTimeOffset]::TryParse($value, [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None, [ref]$parsed)
    }
    if ($parsed.Year -gt 1) { $expiry = $parsed.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture) }
}

$required = 'unknown'
$reportedRequired = $data.PSObject.Properties['reauthorization_required']
if ($null -ne $reportedRequired -and $reportedRequired.Value -is [bool]) {
    $required = $reportedRequired.Value
}

Write-Host '=== CLI login status ==='
Write-Host ('logged_in       : {0}' -f $data.logged_in)
Write-Host ('credential      : {0}' -f $status)
Write-Host ('expires_at_utc  : {0}' -f $expiry)
Write-Host ('reauthorize     : {0}' -f $required)

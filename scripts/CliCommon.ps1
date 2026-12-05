# CliCommon.ps1 —— shared helpers. Dot-source this, never run it directly.

# $IsWindows only exists on PS 6+. Under 5.1 with StrictMode a bare reference throws.
$script:OnWindows = if ($PSVersionTable.PSVersion.Major -ge 6) { $IsWindows } else { $true }

$script:RepoRoot = Split-Path -Parent $PSScriptRoot

function Resolve-CliPath {
    <#
    .SYNOPSIS
        Find the douyin-open-cli executable.
    #>
    param([string]$Explicit)

    if ($Explicit) {
        if (Test-Path $Explicit) { return (Resolve-Path $Explicit).Path }
        throw "CliPath not found: $Explicit"
    }

    if ($env:DOUYIN_OPEN_CLI_BIN) {
        if (Test-Path $env:DOUYIN_OPEN_CLI_BIN) { return (Resolve-Path $env:DOUYIN_OPEN_CLI_BIN).Path }
        Write-Warning "DOUYIN_OPEN_CLI_BIN points at a missing file: $env:DOUYIN_OPEN_CLI_BIN"
    }

    $name = if ($script:OnWindows) { 'douyin-open-cli.exe' } else { 'douyin-open-cli' }
    $candidates = @()

    if ($script:OnWindows) {
        if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA "douyin-open-cli\bin\$name") }
        $candidates += (Join-Path $HOME ".douyin-open-cli\bin\$name")
    } else {
        $candidates += (Join-Path $HOME '.local/bin/douyin-open-cli')
        $candidates += '/usr/local/bin/douyin-open-cli'
        $candidates += '/opt/homebrew/bin/douyin-open-cli'
    }

    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path }
    }

    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    throw @"
douyin-open-cli not found.
Install it, then either put it on PATH or pass -CliPath / set DOUYIN_OPEN_CLI_BIN.
"@
}

function Invoke-Cli {
    <#
    .SYNOPSIS
        Run the CLI and try to parse its JSON envelope. Never throws on API errors.
    #>
    param(
        [Parameter(Mandatory)][string]$Exe,
        [string[]]$Arguments
    )

    $raw  = & $Exe @Arguments 2>&1
    $code = $LASTEXITCODE
    $text = ($raw | Out-String).Trim()

    $json = $null
    try { $json = $text | ConvertFrom-Json } catch { }

    [pscustomobject]@{
        ExitCode = $code
        Raw      = $text
        Json     = $json
    }
}

function Format-Expiry {
    param($Value)
    if (-not $Value) { return '' }
    try { return ([datetime]::Parse([string]$Value)).ToString('yyyy-MM-dd HH:mm:ss') } catch { return [string]$Value }
}

function Write-Utf8Log {
    <#
    .SYNOPSIS
        Append a line to a UTF-8 log that keeps its BOM.
    .DESCRIPTION
        PS 5.1's Add-Content -Encoding UTF8 writes BOM-less bytes, which read back
        as mojibake on a zh-CN system. Write through an explicit encoder instead.
    #>
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line
    )

    $enc = New-Object System.Text.UTF8Encoding($true)
    try {
        if (-not (Test-Path $Path)) {
            [System.IO.File]::WriteAllText($Path, $Line + "`r`n", $enc)
        } else {
            [System.IO.File]::AppendAllText($Path, $Line + "`r`n", $enc)
        }
    } catch {
        Write-Host "log write failed: $($_.Exception.Message)" -ForegroundColor DarkYellow
    }
}

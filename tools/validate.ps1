[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$directories = @((Join-Path $root 'scripts'), $PSScriptRoot)
$scripts = @(Get-ChildItem -LiteralPath $directories -File -Recurse -Filter '*.ps1' | Sort-Object FullName)
if ($scripts.Count -eq 0) {
    throw 'No PowerShell scripts found.'
}

$failed = $false
foreach ($scriptFile in $scripts) {
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($scriptFile.FullName, [ref]$null, [ref]$parseErrors)
    foreach ($parseError in $parseErrors) {
        Write-Error -ErrorAction Continue ('{0}:{1}: {2}' -f $scriptFile.Name, $parseError.Extent.StartLineNumber, $parseError.Message)
        $failed = $true
    }

    $bytes = [IO.File]::ReadAllBytes($scriptFile.FullName)
    if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
        Write-Error -ErrorAction Continue "$($scriptFile.Name) is missing a UTF-8 byte order mark."
        $failed = $true
    }
}

if ($failed) {
    exit 1
}
Write-Output ('Parsed {0} UTF-8-BOM scripts with PowerShell {1}.' -f $scripts.Count, $PSVersionTable.PSVersion)

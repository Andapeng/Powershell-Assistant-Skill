<#
.SYNOPSIS
Builds a small report for files under a directory.

.DESCRIPTION
Demonstrates the style expected by this skill: explicit parameters, LiteralPath,
structured object output, safe array handling, and catchable errors.

.EXAMPLE
./examples/Invoke-SafeFileReport.ps1 -RootPath ./templates -Verbose
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$RootPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $resolvedRoot = Resolve-Path -LiteralPath $RootPath -ErrorAction Stop
    $files = @(Get-ChildItem -LiteralPath $resolvedRoot.ProviderPath -File -ErrorAction Stop)

    foreach ($file in $files) {
        [pscustomobject]@{
            Name          = $file.Name
            FullName      = $file.FullName
            Length        = $file.Length
            LastWriteTime = $file.LastWriteTime
        }
    }
}
catch {
    Write-Error -ErrorRecord $_
    exit 1
}

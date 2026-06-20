<#
.SYNOPSIS
Short description of what this script does.

.DESCRIPTION
Longer description, including target PowerShell version and side effects.

.PARAMETER Path
Example input path.

.EXAMPLE
./script-template.ps1 -Path ./input.txt -Verbose

.EXAMPLE
./script-template.ps1 -Path ./input.txt -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resolve-ExistingFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$LiteralPath
    )

    $resolvedPath = Resolve-Path -LiteralPath $LiteralPath -ErrorAction Stop
    if (-not (Test-Path -LiteralPath $resolvedPath.ProviderPath -PathType Leaf)) {
        throw "Path is not a file: $LiteralPath"
    }

    $resolvedPath.ProviderPath
}

try {
    $resolvedFile = Resolve-ExistingFile -LiteralPath $Path

    if ($PSCmdlet.ShouldProcess($resolvedFile, 'Process file')) {
        [pscustomobject]@{
            Path   = $resolvedFile
            Exists = $true
        }
    }
}
catch {
    Write-Error -ErrorRecord $_
    exit 1
}

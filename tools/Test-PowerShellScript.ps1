<#
.SYNOPSIS
Runs lightweight preflight checks for PowerShell scripts.

.DESCRIPTION
Parses one or more PowerShell files, reports syntax errors, checks for common
high-risk patterns, and optionally runs PSScriptAnalyzer when it is installed.

.PARAMETER Path
One or more literal script paths to check.

.PARAMETER RunPSScriptAnalyzer
Runs Invoke-ScriptAnalyzer if the PSScriptAnalyzer module is available.

.PARAMETER SettingsPath
Optional PSScriptAnalyzer settings file.

.PARAMETER FailOnWarning
Returns exit code 1 when warnings are found.

.EXAMPLE
pwsh ./tools/Test-PowerShellScript.ps1 -Path ./script.ps1 -RunPSScriptAnalyzer
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
    [Alias('FullName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$Path,

    [switch]$RunPSScriptAnalyzer,

    [ValidateNotNullOrEmpty()]
    [string]$SettingsPath,

    [switch]$FailOnWarning
)

begin {
    Set-StrictMode -Version Latest

    $allPaths = [System.Collections.Generic.List[string]]::new()
    $issues = [System.Collections.Generic.List[object]]::new()

    $aliasNames = @(
        '%', '?', 'cat', 'cd', 'chdir', 'clear', 'clc', 'cli', 'clp', 'clv',
        'compare', 'copy', 'cp', 'curl', 'del', 'diff', 'dir', 'echo', 'erase',
        'fc', 'fl', 'foreach', 'ft', 'fw', 'gal', 'gbp', 'gc', 'gci', 'gcm',
        'gcs', 'gdr', 'gi', 'gjb', 'gl', 'gm', 'gmo', 'gp', 'gps', 'group',
        'gsv', 'gu', 'gv', 'gwmi', 'h', 'history', 'iex', 'ii', 'ipal',
        'ipcsv', 'kill', 'lp', 'ls', 'man', 'md', 'measure', 'mi', 'mount',
        'move', 'mp', 'mv', 'nal', 'ndr', 'ni', 'nmo', 'nsn', 'nv', 'ogv',
        'popd', 'ps', 'pushd', 'pwd', 'r', 'rbp', 'rcjb', 'rcsn', 'rd', 'rdr',
        'ren', 'ri', 'rjb', 'rm', 'rmdir', 'rmo', 'rni', 'rnp', 'rp', 'rsn',
        'rsnp', 'rujb', 'rv', 'rvpa', 'rwmi', 'sajb', 'sal', 'saps', 'sasv',
        'sbp', 'sc', 'select', 'set', 'si', 'sl', 'sleep', 'sort', 'sp',
        'spps', 'spsv', 'start', 'sv', 'swmi', 'tee', 'type', 'where', 'wjb',
        'write'
    )

    $commandsRequiringEncoding = @('Set-Content', 'Add-Content', 'Out-File')
    $dangerousCommands = @('Invoke-Expression', 'iex')
    $sensitiveCommands = @('Set-ExecutionPolicy')

    function Add-Issue {
        param(
            [Parameter(Mandatory)]
            [ValidateSet('Error', 'Warning', 'Info')]
            [string]$Severity,

            [Parameter(Mandatory)]
            [string]$File,

            [Parameter(Mandatory)]
            [string]$Message,

            [int]$Line = 0,

            [int]$Column = 0,

            [string]$Rule = 'Preflight'
        )

        [void]$issues.Add([pscustomobject]@{
            Severity = $Severity
            File     = $File
            Line     = $Line
            Column   = $Column
            Rule     = $Rule
            Message  = $Message
        })
    }

    function Test-CommandHasParameter {
        param(
            [Parameter(Mandatory)]
            [System.Management.Automation.Language.CommandAst]$CommandAst,

            [Parameter(Mandatory)]
            [string]$Name
        )

        foreach ($element in $CommandAst.CommandElements) {
            if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and
                $element.ParameterName -eq $Name) {
                return $true
            }
        }

        return $false
    }

    function Get-CommandExtentLocation {
        param(
            [Parameter(Mandatory)]
            [System.Management.Automation.Language.Ast]$Ast
        )

        [pscustomobject]@{
            Line   = $Ast.Extent.StartLineNumber
            Column = $Ast.Extent.StartColumnNumber
        }
    }
}

process {
    foreach ($item in $Path) {
        [void]$allPaths.Add($item)
    }
}

end {
    $approvedVerbs = @(Get-Verb | ForEach-Object { $_.Verb })
    $resolvedFiles = [System.Collections.Generic.List[string]]::new()

    foreach ($item in $allPaths) {
        try {
            $resolvedPaths = @(Resolve-Path -LiteralPath $item -ErrorAction Stop)
            foreach ($resolvedPath in $resolvedPaths) {
                if (-not (Test-Path -LiteralPath $resolvedPath.ProviderPath -PathType Leaf)) {
                    Add-Issue -Severity Error -File $item -Message 'Path is not a file.'
                    continue
                }

                [void]$resolvedFiles.Add($resolvedPath.ProviderPath)
            }
        }
        catch {
            Add-Issue -Severity Error -File $item -Message "Cannot resolve path: $($PSItem.Exception.Message)"
        }
    }

    foreach ($file in $resolvedFiles) {
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            $file,
            [ref]$tokens,
            [ref]$parseErrors
        )

        foreach ($parseError in $parseErrors) {
            Add-Issue `
                -Severity Error `
                -File $file `
                -Line $parseError.Extent.StartLineNumber `
                -Column $parseError.Extent.StartColumnNumber `
                -Rule 'ParseError' `
                -Message $parseError.Message
        }

        $commandAsts = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst]
        }, $true)

        foreach ($commandAst in $commandAsts) {
            $commandName = $commandAst.GetCommandName()
            if ([string]::IsNullOrWhiteSpace($commandName)) {
                continue
            }

            $location = Get-CommandExtentLocation -Ast $commandAst

            if ($commandName -in $dangerousCommands) {
                Add-Issue `
                    -Severity Error `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'AvoidInvokeExpression' `
                    -Message 'Avoid Invoke-Expression; use the call operator with explicit arguments.'
            }

            if ($commandName -in $aliasNames) {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'AvoidAliases' `
                    -Message "Avoid alias '$commandName' in scripts; use the full command name."
            }

            if ($commandName -in $sensitiveCommands) {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'SensitiveCommand' `
                    -Message "Review use of '$commandName'; prefer process-scoped or documented policy changes."
            }

            if ($commandName -in $commandsRequiringEncoding -and
                -not (Test-CommandHasParameter -CommandAst $commandAst -Name 'Encoding')) {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'ExplicitEncoding' `
                    -Message "Specify -Encoding when using '$commandName'."
            }

            if ($commandName -eq 'Write-Host') {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'AvoidWriteHost' `
                    -Message 'Prefer pipeline output, Write-Verbose, Write-Warning, or Write-Information unless interactive UI is intended.'
            }
        }

        $functionAsts = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
        }, $true)

        foreach ($functionAst in $functionAsts) {
            $functionName = $functionAst.Name
            $location = Get-CommandExtentLocation -Ast $functionAst

            if ($functionName -notmatch '^[A-Za-z]+-[A-Za-z0-9]+$') {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'FunctionNameFormat' `
                    -Message "Function '$functionName' should use Verb-Noun naming."
                continue
            }

            $verb = ($functionName -split '-', 2)[0]
            if ($verb -notin $approvedVerbs) {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Line $location.Line `
                    -Column $location.Column `
                    -Rule 'UseApprovedVerbs' `
                    -Message "Function '$functionName' uses an unapproved verb. Check Get-Verb."
            }
        }
    }

    if ($RunPSScriptAnalyzer) {
        $module = Get-Module -ListAvailable -Name PSScriptAnalyzer | Select-Object -First 1
        if ($null -eq $module) {
            foreach ($file in $resolvedFiles) {
                Add-Issue `
                    -Severity Warning `
                    -File $file `
                    -Rule 'PSScriptAnalyzerUnavailable' `
                    -Message 'PSScriptAnalyzer is not installed; skipped analyzer checks.'
            }
        }
        else {
            Import-Module PSScriptAnalyzer -ErrorAction Stop

            foreach ($file in $resolvedFiles) {
                $analyzerParams = @{
                    Path = $file
                }

                if ($SettingsPath) {
                    $analyzerParams.Settings = $SettingsPath
                }

                $analyzerResults = @(Invoke-ScriptAnalyzer @analyzerParams)
                foreach ($result in $analyzerResults) {
                    Add-Issue `
                        -Severity ([string]$result.Severity) `
                        -File $file `
                        -Line $result.Line `
                        -Column $result.Column `
                        -Rule $result.RuleName `
                        -Message $result.Message
                }
            }
        }
    }

    if ($issues.Count -eq 0) {
        Write-Host "OK: checked $($resolvedFiles.Count) file(s)."
        exit 0
    }

    $issues |
        Sort-Object File, Line, Column, Severity |
        Format-Table -AutoSize

    $hasErrors = @($issues | Where-Object { $_.Severity -eq 'Error' }).Count -gt 0
    $hasWarnings = @($issues | Where-Object { $_.Severity -eq 'Warning' }).Count -gt 0

    if ($hasErrors -or ($FailOnWarning -and $hasWarnings)) {
        exit 1
    }

    exit 0
}

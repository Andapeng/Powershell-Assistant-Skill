# PowerShell Patterns Reference

This reference is intentionally separate from `SKILL.md` so agents can keep the main skill compact and load details only for complex generation or debugging.

## Version targets

Use this compatibility rule unless the task says otherwise:

- **Windows PowerShell 5.1**: safest default for enterprise Windows machines. Avoid `ForEach-Object -Parallel`, ternary operators, null coalescing, pipeline chain operators, and newer native command behavior.
- **PowerShell 7+ (`pwsh`)**: preferred for cross-platform automation, modern JSON behavior, improved native command handling, and parallelism.

Version guard:

```powershell
if ($PSVersionTable.PSVersion.Major -lt 7) {
    throw 'This script requires PowerShell 7 or newer.'
}
```

## Advanced function template

```powershell
function Invoke-SafeOperation {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [switch]$Force
    )

    begin {
        Set-StrictMode -Version Latest
    }

    process {
        $resolvedPath = Resolve-Path -LiteralPath $Path -ErrorAction Stop

        if ($PSCmdlet.ShouldProcess($resolvedPath, 'Run safe operation')) {
            # Do work here.
        }
    }
}
```

## Safe file traversal

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$RootPath,

    [Parameter()]
    [string]$Filter = '*.log'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$files = @(
    Get-ChildItem -LiteralPath $RootPath -Filter $Filter -File -Recurse -ErrorAction Stop
)

foreach ($file in $files) {
    [pscustomobject]@{
        FullName = $file.FullName
        Length   = $file.Length
        Modified = $file.LastWriteTimeUtc
    }
}
```

## JSON read/write

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ConfigPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$json = Get-Content -LiteralPath $ConfigPath -Raw -Encoding utf8
$config = $json | ConvertFrom-Json

$config | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $ConfigPath -Encoding utf8
```

Notes:

- `ConvertTo-Json` defaults to shallow depth and may truncate nested objects.
- `ConvertFrom-Json` returns `PSCustomObject`; use `.PropertyName` access or convert deliberately.
- For huge JSON files, prefer .NET streaming APIs instead of loading the whole file.

## CSV import/export

```powershell
$rows = Import-Csv -LiteralPath $InputPath

$result = foreach ($row in $rows) {
    [pscustomobject]@{
        Name  = $row.Name
        Email = $row.Email.ToLowerInvariant()
    }
}

$result | Export-Csv -LiteralPath $OutputPath -NoTypeInformation -Encoding utf8
```

## Robust try/catch

```powershell
try {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
} catch {
    $message = @(
        "Failed to read path: $Path"
        "Reason: $($_.Exception.Message)"
        "Category: $($_.CategoryInfo.Category)"
    ) -join [Environment]::NewLine

    throw $message
}
```

Use `throw` when the caller should fail. Use `Write-Error` when reporting a non-terminating error and continuing is intentional.

## Destructive operation pattern

```powershell
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ })]
    [string]$Path,

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$item = Get-Item -LiteralPath $Path -Force:$Force

if ($PSCmdlet.ShouldProcess($item.FullName, 'Remove item')) {
    Remove-Item -LiteralPath $item.FullName -Recurse -Force:$Force -ErrorAction Stop
}
```

Validation command:

```powershell
.\Remove-Thing.ps1 -Path .\sample -WhatIf
```

## Native command invocation

Prefer array arguments so PowerShell does not mangle spaces or quotes:

```powershell
$exe = 'git'
$arguments = @('status', '--short', '--branch')

$output = & $exe @arguments 2>&1
$exitCode = $LASTEXITCODE

if ($exitCode -ne 0) {
    throw "Native command failed ($exitCode): $exe $($arguments -join ' ')`n$output"
}

$output
```

Rules:

- Use `&` to invoke a command stored in a variable.
- Use argument arrays and splatting for paths containing spaces.
- Check `$LASTEXITCODE` immediately after the native command.
- Avoid building one large command string unless invoking through a shell is required.

## Regex and replace

```powershell
if ($Text -match '^(?<name>[^=]+)=(?<value>.*)$') {
    [pscustomobject]@{
        Name  = $Matches.name
        Value = $Matches.value
    }
}

$escaped = [regex]::Escape($LiteralText)
$updated = $Content -replace $escaped, 'replacement'
```

Remember:

- `-replace` uses regex, not literal string replacement.
- `$Matches` is global-ish within scope and overwritten by the next successful `-match`.
- For literal replace, prefer `.Replace($old, $new)` when regex is not needed.

## Pipeline vs foreach

Use `foreach` when you need:

- `break`, `continue`, or clear control flow;
- multiple statements with error handling;
- better performance on large in-memory collections.

Use pipeline commands when you need:

- streaming behavior;
- simple filtering/projection;
- idiomatic cmdlet chaining.

```powershell
$largeItems |
    Where-Object { $_.Enabled } |
    Select-Object Name, Id
```

```powershell
foreach ($item in $items) {
    if (-not $item.Enabled) {
        continue
    }

    [pscustomobject]@{
        Name = $item.Name
        Id   = $item.Id
    }
}
```

## Common parser errors

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `Unexpected token` | Missing quote, comma, brace, or parenthesis before the reported token | Inspect the previous lines, not only the reported line |
| `Missing closing '}'` | Nested script block not closed | Count braces in `param`, `if`, `foreach`, `try/catch`, hashtables |
| `An expression was expected after '('` | Empty command/function call syntax copied from another language | PowerShell functions do not require parentheses for normal invocation |
| `The string is missing the terminator` | Broken quote or here-string terminator | Here-string closing `"@` or `'@` must start at column 1 |
| `A positional parameter cannot be found` | Wrong parameter name, missing comma in array, or native command quoting issue | Use named parameters and splatted argument arrays |

## Parser validation from a shell

PowerShell script:

```powershell
$scriptPath = './script.ps1'
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath $scriptPath),
    [ref]$tokens,
    [ref]$errors
) > $null

if ($errors.Count -gt 0) {
    $errors | Format-Table Extent, ErrorId, Message -AutoSize
    exit 1
}
```

Bash command for CI or agents:

```bash
pwsh -NoProfile -Command '$tokens=$null; $errors=$null; [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath "./script.ps1"), [ref]$tokens, [ref]$errors) > $null; if ($errors.Count -gt 0) { $errors | Format-Table Extent, ErrorId, Message -AutoSize; exit 1 }'
```

If PSScriptAnalyzer is available:

```powershell
Invoke-ScriptAnalyzer -Path ./script.ps1 -Severity Warning,Error
```

## Review checklist for generated scripts

- Does it target the correct PowerShell version?
- Are all parameters declared at the top and typed?
- Are paths handled with `-LiteralPath` and `Join-Path`?
- Are destructive actions behind `ShouldProcess` or explicit confirmation?
- Are native commands invoked with arrays and checked via `$LASTEXITCODE`?
- Does the script emit useful objects rather than formatted strings?
- Are secrets accepted as `SecureString`, environment variables, or secret-store references instead of literals?
- Does it avoid aliases and interactive prompts in automation?
- Is there a parser-check or dry-run command?

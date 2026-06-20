# PowerShell patterns and troubleshooting reference

Read this reference when the main skill checklist is not enough. Prefer copying
small, proven patterns from here over generating new PowerShell shapes from
memory.

## Minimal script contracts

### Read-only inventory script

```powershell
#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Get-ChildItem -LiteralPath $Path -File |
    Select-Object -Property Name, FullName, Length, LastWriteTime
```

### State-changing script with WhatIf support

```powershell
#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$item = Get-Item -LiteralPath $Path -ErrorAction Stop

if ($PSCmdlet.ShouldProcess($item.FullName, 'Remove item')) {
    Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
}
```

### CI-friendly top-level script

```powershell
#requires -Version 5.1
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    # Main work here.
    exit 0
}
catch {
    Write-Error -ErrorRecord $_
    exit 1
}
```

Use `exit` only at the top level. In functions and modules, throw errors and let
the caller choose the process exit behavior.

## Parameters

### Good parameter shape

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string]$ComputerName,

    [Parameter()]
    [ValidateRange(1, 1440)]
    [int]$TimeoutMinutes = 30,

    [Parameter()]
    [switch]$Force
)
```

### Pipeline input

```powershell
function Get-Thing {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    process {
        [pscustomobject]@{
            Name = $Name
            Found = $true
        }
    }
}
```

Pipeline-aware functions usually do the work in `process`, initialize shared
state in `begin`, and summarize in `end`.

## Quoting and interpolation

### Literal versus expandable strings

```powershell
$literal = 'C:\Temp\$Name.txt'
$expanded = "Hello, $Name"
$safeAdjacentInterpolation = "${Name}_suffix"
```

### Here-strings

```powershell
$json = @'
{
  "name": "example",
  "enabled": true
}
'@
```

The closing `'@` or `"@` must start at column 1. Do not indent it.

### Avoid Invoke-Expression

Bad:

```powershell
$command = "git commit -m '$Message'"
Invoke-Expression $command
```

Good:

```powershell
$arguments = @('commit', '-m', $Message)
& git @arguments
if ($LASTEXITCODE -ne 0) {
    throw "git failed with exit code $LASTEXITCODE"
}
```

## Paths and files

### Resolve a user path without wildcard expansion

```powershell
$item = Get-Item -LiteralPath $Path -ErrorAction Stop
$fullName = $item.FullName
```

### Build paths safely

```powershell
$childPath = Join-Path -Path $Root -ChildPath 'logs'
$logPath = Join-Path -Path $childPath -ChildPath 'run.log'
```

For Windows PowerShell 5.1 compatibility, avoid `Join-Path -AdditionalChildPath`.

### Ensure a directory exists

```powershell
if (-not (Test-Path -LiteralPath $Directory -PathType Container)) {
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
}
```

### Encoding notes

PowerShell 7 defaults to UTF-8 without BOM for many file cmdlets. Windows
PowerShell 5.1 often uses different defaults. Specify encoding when it matters:

```powershell
Set-Content -LiteralPath $Path -Value $Content -Encoding UTF8
```

If exact no-BOM behavior is required in Windows PowerShell 5.1, use .NET APIs
instead of assuming `-Encoding UTF8` means no BOM.

## Error handling

### Convert cmdlet errors into catchable failures

```powershell
try {
    Get-Item -LiteralPath $Path -ErrorAction Stop
}
catch {
    throw "Path not found or inaccessible: $Path"
}
```

### Preserve original error details when useful

```powershell
catch {
    $message = "Failed to process '$Path': $($_.Exception.Message)"
    throw [System.InvalidOperationException]::new($message, $_.Exception)
}
```

### Native process wrapper

```powershell
function Invoke-NativeCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$FilePath,

        [Parameter()]
        [string[]]$ArgumentList = @()
    )

    & $FilePath @ArgumentList
    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        throw "'$FilePath' failed with exit code $exitCode"
    }
}
```

Use this only when stdout/stderr can stream directly. If the caller needs to
capture stdout, stderr, and exit code separately, use `Start-Process` with
redirected temporary files or .NET `System.Diagnostics.Process`.

## Objects, arrays, and formatting

### Create structured output

```powershell
[pscustomobject]@{
    Name = $item.Name
    FullName = $item.FullName
    SizeBytes = $item.Length
}
```

### Count pipeline output safely

```powershell
$files = @(Get-ChildItem -LiteralPath $Path -File)
if ($files.Count -eq 0) {
    Write-Verbose 'No files found.'
}
```

Without `@(...)`, zero results may be `$null` and one result may be a scalar.

### Do not format early

Bad:

```powershell
$rows = Get-Process | Format-Table Name, Id
$rows | ConvertTo-Json
```

Good:

```powershell
$rows = Get-Process | Select-Object -Property Name, Id
$rows | ConvertTo-Json -Depth 3
```

`Format-Table`, `Format-List`, and `Out-String` are display boundaries.

## JSON, CSV, and data files

### JSON depth

```powershell
$data | ConvertTo-Json -Depth 10
```

The default depth is often too shallow for nested API payloads.

### Read JSON as objects

```powershell
$config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
```

Use `-Raw` so the parser receives one complete JSON string.

### CSV import

```powershell
$rows = Import-Csv -LiteralPath $CsvPath
foreach ($row in $rows) {
    [pscustomobject]@{
        Name = $row.Name
        Enabled = [bool]::Parse($row.Enabled)
    }
}
```

CSV values are strings. Convert types explicitly.

## Remoting and scheduled tasks

### Remoting variable capture

```powershell
$serviceName = 'Spooler'
Invoke-Command -ComputerName $ComputerName -ScriptBlock {
    param([string]$Name)
    Get-Service -Name $Name
} -ArgumentList $serviceName
```

Prefer `param()` plus `-ArgumentList` over relying on `$using:` when compatibility
or clarity matters.

### Scheduled task caveats

- The working directory may be `C:\Windows\System32`.
- Environment variables and mapped drives may differ from an interactive shell.
- Use absolute paths.
- Set transcript/log paths explicitly.
- Return a meaningful process exit code.

## Version-specific traps

### Windows PowerShell 5.1

- No null-coalescing operator `??`.
- No ternary operator.
- No `ForEach-Object -Parallel`.
- Older TLS defaults can break web requests. Set TLS 1.2 when needed:

  ```powershell
  [Net.ServicePointManager]::SecurityProtocol =
      [Net.ServicePointManager]::SecurityProtocol -bor
      [Net.SecurityProtocolType]::Tls12
  ```

- `Invoke-WebRequest` can depend on Internet Explorer components on older
  systems unless `-UseBasicParsing` is used.

### PowerShell 7+

- Native argument passing improved, but behavior can differ from 5.1.
- Many modules still load through Windows compatibility on Windows.
- `ForEach-Object -Parallel` has runspace serialization and state-sharing
  constraints; avoid it unless parallelism is necessary and tested.

## Diagnostics snippets

### Show runtime context

```powershell
[pscustomobject]@{
    PSVersion = $PSVersionTable.PSVersion.ToString()
    PSEdition = $PSVersionTable.PSEdition
    OS = [System.Environment]::OSVersion.VersionString
    CurrentDirectory = (Get-Location).Path
    User = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
}
```

On non-Windows platforms,
`[System.Security.Principal.WindowsIdentity]::GetCurrent()` may not be valid.
Use it only for Windows diagnostics.

### Inspect a value

```powershell
[pscustomobject]@{
    Type = if ($null -eq $Value) { '<null>' } else { $Value.GetType().FullName }
    Value = $Value
} | ConvertTo-Json -Depth 5
```

### Parser validation

```powershell
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath $ScriptPath),
    [ref]$tokens,
    [ref]$errors
) | Out-Null

if ($errors.Count -gt 0) {
    $errors | Format-List *
    exit 1
}
```

## Common symptoms and likely causes

| Symptom | Likely cause | First fix |
| --- | --- | --- |
| `Unexpected token` | Quoting, missing brace, bad here-string terminator | Parse file and inspect nearby delimiters |
| `A parameter cannot be found` | Wrong runtime/module version or parameter name | Check `Get-Command ... -Syntax` |
| `Cannot bind argument to parameter` | Null, wrong type, empty string | Add validation and inspect type |
| Catch block did not run | Non-terminating error | Add `-ErrorAction Stop` |
| Native command sees broken args | Built command as string or pre-quoted args | Use argument array and call operator |
| JSON output has `...` | `ConvertTo-Json` depth too low | Increase `-Depth` |
| `.Count` is missing or unexpected | Scalar/null pipeline result | Wrap with `@(...)` |
| Output polluted with logs | Used `Write-Output` for diagnostics | Use `Write-Verbose` or `Write-Information` |
| Works interactively, fails in task/CI | Different cwd, identity, profile, env, execution policy | Use absolute paths and log runtime context |

## Pre-delivery review checklist

- Runtime version is explicit.
- No unsupported syntax for the selected runtime.
- Inputs are in `param()` and validated.
- User paths use `-LiteralPath`.
- No `Invoke-Expression` unless there is a documented exceptional reason.
- Cmdlet failures that must stop use `-ErrorAction Stop`.
- Native command exit codes are checked.
- Data output remains objects until display/export.
- Destructive actions support `ShouldProcess`/`-WhatIf`.
- Secrets are never written to logs or errors.
- Script has at least one example invocation.
- Validation result or validation limitation is reported.

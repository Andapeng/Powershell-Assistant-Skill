# PowerShell Authoring Guide

This guide expands the compact checklist in `SKILL.md`. Load it only when a task needs detailed PowerShell guidance.

## Runtime decisions

PowerShell correctness depends heavily on runtime.

- Windows PowerShell 5.1:
  - Runs on .NET Framework.
  - Default file encoding differs from PowerShell 7.
  - Does not support newer operators such as `??`, `?.`, and ternary `? :`.
- PowerShell 7+:
  - Runs cross-platform on .NET.
  - Better native command behavior and UTF-8 defaults.
  - Some Windows-only modules may require Windows compatibility.

If the target runtime is unknown, write portable syntax that works in both 5.1 and 7+.

## Script structure

Use this order for scripts:

1. Comment-based help.
2. `[CmdletBinding(SupportsShouldProcess = $true)]` when the script changes state.
3. `param(...)` with typed and validated parameters.
4. `Set-StrictMode -Version Latest`.
5. Helper functions.
6. Main execution in a `try` block.

Prefer this shape:

```powershell
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Name
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    # Main logic.
}
catch {
    Write-Error -ErrorRecord $_
    exit 1
}
```

## Functions

Reusable functions should be advanced functions:

- Use an approved verb: check with `Get-Verb`.
- Use singular nouns unless a plural noun is part of the domain term.
- Return objects instead of formatted strings.
- Put pipeline work in `process {}`.
- Use `SupportsShouldProcess` for changes or deletion.

```powershell
function Get-Widget {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    process {
        [pscustomobject]@{
            Name = $Name
        }
    }
}
```

## Parameter patterns

Good defaults:

- `[string]` plus `[ValidateNotNullOrEmpty()]` for required text.
- `[string[]]` for multiple names or paths.
- `[switch]` for flags.
- `[ValidateSet('One', 'Two')]` for closed choices.
- `[datetime]`, `[int]`, `[long]`, `[version]`, or `[uri]` instead of parsing strings later.

Avoid:

- Boolean CLI flags like `[bool]$Force`; use `[switch]$Force`.
- Untyped parameters when type conversion matters.
- Relying on positional parameters in scripts.

## Paths and files

PowerShell path handling has provider semantics. File-system paths are not always plain strings.

- Use `-LiteralPath` for user-provided paths so wildcard characters are not expanded.
- Use `Join-Path` for path composition.
- Use `Resolve-Path -LiteralPath` when the path must already exist.
- Use `Test-Path -LiteralPath` before optional reads.
- Specify encoding on writes:

```powershell
Set-Content -LiteralPath $Path -Value $Content -Encoding UTF8
```

For Windows PowerShell 5.1, `-Encoding utf8` writes a BOM. If BOM-less UTF-8 is required in 5.1, use .NET APIs.

## Arrays and pipeline traps

Common bug: a single object is not always an array.

Use `@(...)` when count or indexing matters:

```powershell
$items = @(Get-ChildItem -LiteralPath $Root)
if ($items.Count -eq 0) {
    Write-Verbose 'No items found.'
}
```

Do not use `ForEach-Object` when a normal `foreach` loop is clearer and easier to debug.

## Error handling

Many cmdlets emit non-terminating errors. `try`/`catch` only catches terminating errors.

Use `-ErrorAction Stop` on commands whose failures must be caught:

```powershell
try {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
}
catch {
    throw "Failed to read '$Path': $($PSItem.Exception.Message)"
}
```

Use `throw` inside functions when callers should handle failures. Use `Write-Error` for recoverable errors that should continue through the pipeline.

## Native commands

Do not build command strings and pass them to `Invoke-Expression`.

Prefer explicit executable and argument arrays:

```powershell
$exe = 'git'
$arguments = @('status', '--short')
& $exe @arguments
if ($LASTEXITCODE -ne 0) {
    throw "git failed with exit code $LASTEXITCODE"
}
```

Quoting rules differ between PowerShell and the native program. Keeping each argument as a separate array item avoids most quoting bugs.

## Objects and output

PowerShell pipelines work best with objects:

```powershell
[pscustomobject]@{
    Path   = $Path
    Exists = Test-Path -LiteralPath $Path
}
```

Avoid `Write-Host` except for deliberate interactive UI. Use:

- `Write-Output` or bare output for pipeline data.
- `Write-Verbose` for optional detail.
- `Write-Warning` for warnings.
- `Write-Information` for informational messages.
- `Write-Error` for errors.

## Destructive operations

For commands that modify or delete state:

- Add `[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]`.
- Wrap the operation in `$PSCmdlet.ShouldProcess(...)`.
- Provide a safe example using `-WhatIf`.

```powershell
if ($PSCmdlet.ShouldProcess($Path, 'Remove item')) {
    Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
}
```

## Compatibility shortcuts

When targeting both Windows PowerShell 5.1 and PowerShell 7+:

- Avoid `ForEach-Object -Parallel`.
- Avoid null-coalescing and ternary operators.
- Avoid class-based features unless necessary.
- Use explicit module version requirements if a cmdlet parameter is version-specific.
- Do not assume UTF-8 without specifying encoding.

---
name: powershell-assistant
description: Use this skill whenever an agent needs to write, review, debug, or explain PowerShell (.ps1/.psm1/.psd1) scripts. It focuses on producing correct scripts on the first attempt, avoiding common PowerShell syntax and runtime mistakes, and minimizing token use by relying on compact checklists and reusable patterns.
---

# PowerShell Assistant Skill

This skill helps any agent write and repair PowerShell reliably. Prefer correctness, explicit assumptions, object-oriented PowerShell patterns, and small reusable templates over long explanations.

## When to use

Use this skill for:

- Writing or changing `.ps1`, `.psm1`, `.psd1`, CI PowerShell steps, Windows automation, Azure/M365/AD scripts, or cross-platform `pwsh` scripts.
- Debugging PowerShell parser errors, parameter binding errors, pipeline/object-shape bugs, native command invocation issues, path/encoding issues, and module import failures.
- Translating Bash/CMD/Python automation into PowerShell.
- Reviewing generated PowerShell before giving it to a user or committing it.

## Default assumptions

If the user does not specify environment details:

- Target Windows PowerShell 5.1 compatibility unless PowerShell 7+ features are clearly required.
- Make scripts safe by default: support `-WhatIf` for destructive operations, avoid deleting/overwriting without an explicit parameter, and never print secrets.
- Prefer built-in cmdlets and .NET APIs over external tools.
- Use object pipelines, not text parsing, whenever a cmdlet returns objects.
- State only the assumptions that affect execution.

Ask for missing details only when they are necessary to avoid data loss, security risk, or a materially wrong script. Otherwise choose conservative defaults and continue.

## Minimal workflow

1. Identify the target PowerShell version, OS, required modules, privileges, input data shape, and destructive side effects.
2. Choose the smallest script shape:
   - one-liner for simple inspection;
   - script with `param()` for reusable automation;
   - advanced function only when pipeline input, `-WhatIf`, or module reuse is needed.
3. Draft with the correctness checklist below.
4. Mentally parse PowerShell-specific syntax before responding or committing.
5. Provide the script first, then only the run command and important assumptions.

## Correctness checklist

Before finalizing any PowerShell, check these items:

- Script parameters are in a top-level `param(...)` block before executable statements.
- Use `[CmdletBinding()]` and typed parameters for reusable scripts/functions.
- Use `[switch]` for flags instead of `[bool]` parameters.
- Put `$ErrorActionPreference = 'Stop'` near the top of scripts that should fail fast.
- Use `Set-StrictMode -Version Latest` in scripts unless interacting with legacy loose objects.
- Use `-LiteralPath` for user-provided paths and `Join-Path` for path construction.
- Quote strings intentionally:
  - single quotes for literals;
  - double quotes only when expansion is needed;
  - `$($expr)` for property/index expansion inside strings.
- Compare with `$null` on the left: `$null -eq $value`, `$null -ne $value`.
- Preserve arrays with `@(...)` when a command may return zero or one object.
- Use splatting (`@params`) for commands with many parameters.
- Use `try/catch` only around operations that should be handled; include useful context in errors.
- For destructive cmdlets/functions, use `SupportsShouldProcess` and honor `-WhatIf`.
- For native commands, check `$LASTEXITCODE`; do not assume `$?` is enough.
- Avoid aliases in scripts (`Where-Object`, not `?`; `ForEach-Object`, not `%`).
- Avoid parsing formatted text from `Format-*`; format only at the presentation boundary.
- Use `ConvertTo-Json -Depth N` for nested objects.
- Use `-Encoding utf8` deliberately when writing files. For Windows PowerShell 5.1 compatibility, mention encoding differences if relevant.
- Do not use Bash syntax (`$(cmd)` command substitution, `$VAR`, `&&` for Windows PowerShell 5.1, here-docs with `<<EOF`, `/` path assumptions) unless invoking a native shell intentionally.

## Compact generation templates

### Safe script skeleton

```powershell
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$resolvedPath = Resolve-Path -LiteralPath $Path

if ($PSCmdlet.ShouldProcess($resolvedPath, 'Describe operation here')) {
    # Perform the operation.
}
```

### Native command wrapper

```powershell
$output = & $Executable @Arguments 2>&1
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0) {
    throw "Command failed with exit code $exitCode: $Executable $($Arguments -join ' ')`n$output"
}
```

### Parse-check command

Use this before committing generated scripts when PowerShell is available:

```powershell
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath './script.ps1'),
    [ref]$tokens,
    [ref]$errors
) > $null
if ($errors.Count -gt 0) { $errors | Format-List; exit 1 }
```

## Debugging workflow

When fixing broken PowerShell:

1. Classify the failure:
   - parser/syntax error;
   - parameter binding error;
   - runtime exception;
   - pipeline object-shape mismatch;
   - native command exit code;
   - module/version/environment issue.
2. Request or infer the minimum evidence: exact error text, line/char, command invocation, `$PSVersionTable`, module versions, and sample input.
3. Fix the smallest failing construct first.
4. Re-run a parser check or provide the exact validation command.
5. Explain the root cause briefly, then provide the corrected script or diff.

## Frequent fixes

- `"Value: $obj.Name"` prints the object plus `.Name`; use `"Value: $($obj.Name)"`.
- A command returning one item is not always an array; wrap it: `$items = @(Get-ChildItem ...)`.
- `return` inside `ForEach-Object` returns from the script block, not necessarily the outer function flow expected by beginners; prefer `foreach` for control flow.
- `Format-Table` destroys object data for later pipeline steps; use `Select-Object` or keep raw objects until the end.
- `-match` populates `$Matches`; it is overwritten by each match and is not reliable across pipeline iterations without copying.
- `Write-Host` is for host display only; use output objects for machine-readable results and `Write-Verbose` for diagnostics.
- `Remove-Item -Recurse` should usually be protected with `ShouldProcess`, explicit path validation, and optional `-Force`.

## Token-saving response format

For normal generation, answer in this order:

1. Script/code block.
2. Run command.
3. Short assumptions or notes, only if important.

For debugging, answer in this order:

1. Root cause in one or two sentences.
2. Corrected code or minimal patch.
3. Validation command.

For deeper examples and reusable patterns, read `references/powershell-patterns.md` only when needed.

# PowerShell Debugging Playbook

Use this playbook when a user provides a failing script, error message, or unclear behavior.

## First response pattern

1. Restate the failure in one sentence.
2. Identify the most likely category:
   - Parse error
   - Parameter binding
   - Path or provider issue
   - Non-terminating error not caught
   - Pipeline or array shape bug
   - Native command quoting or exit code
   - Runtime/module/version mismatch
   - Permission or execution policy
3. Give the smallest fix first.
4. Show a verification command.

## Minimal triage commands

Syntax parse:

```powershell
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath './script.ps1'),
    [ref]$tokens,
    [ref]$errors
) | Out-Null
$errors | Format-List *
```

Runtime and platform:

```powershell
$PSVersionTable
Get-ExecutionPolicy -List
```

Module availability:

```powershell
Get-Module -ListAvailable ModuleName
Get-Command CommandName -ErrorAction SilentlyContinue
```

Verbose execution:

```powershell
./script.ps1 -Verbose
```

Strict mode repro:

```powershell
Set-StrictMode -Version Latest
```

## Error categories and fixes

### Parse errors

Symptoms:

- `Missing closing '}'`
- `Unexpected token`
- `The string is missing the terminator`

Fix strategy:

- Check here-strings: `@"` and `"@` must be at the beginning of their own lines.
- Check hashtable separators: use `;` or new lines between entries.
- Check subexpressions inside strings: use `$($value.Property)`.
- Avoid smart quotes copied from rich text.

### Parameter binding errors

Symptoms:

- `A parameter cannot be found`
- `Cannot convert value`
- `Parameter set cannot be resolved`

Fix strategy:

- Verify the command exists in the target runtime: `Get-Command Name -Syntax`.
- Check module version differences.
- Prefer named parameters.
- Remove conflicting parameter-set combinations.

### Path and wildcard issues

Symptoms:

- File not found even though the path exists.
- Paths with `[` or `]` fail.
- UNC or registry paths behave unexpectedly.

Fix strategy:

- Use `-LiteralPath` for input paths.
- Resolve early when existence is required.
- Avoid manual path concatenation.

### Try/catch does not catch

Symptoms:

- Script continues after a failed cmdlet.
- `catch` block never runs.

Fix strategy:

- Add `-ErrorAction Stop` to the failing cmdlet.
- Set `$ErrorActionPreference = 'Stop'` only when appropriate for the script.
- Remember native commands do not throw; check `$LASTEXITCODE`.

### Pipeline shape bugs

Symptoms:

- Works for multiple items but fails for one item.
- `.Count` is missing or unexpected.
- A string is iterated character by character.

Fix strategy:

- Wrap command results with `@(...)` when count matters.
- Use `foreach ($item in $items)` for clarity.
- Add tests for zero, one, and many items.

### Native command quoting

Symptoms:

- Arguments with spaces split incorrectly.
- Quotes are passed to the native program unexpectedly.
- Command succeeds manually but fails in script.

Fix strategy:

- Use the call operator with an argument array.
- Do not use `Invoke-Expression`.
- Print arguments for inspection:

```powershell
$arguments | ForEach-Object { Write-Verbose "ARG: [$_]" }
```

### Permission and execution policy

Symptoms:

- `running scripts is disabled`
- Access denied
- UAC-related failures

Fix strategy:

- Prefer process-scoped execution policy for one run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\script.ps1
```

- Do not permanently weaken execution policy unless the user explicitly asks.
- Check whether elevation is required.

## Debugging prompts for agents

Ask or infer these details when necessary:

- Which PowerShell version and OS?
- Exact command used to run the script.
- Full error text including line and char.
- Whether the script runs locally, in CI, remoting, scheduled task, or another host.
- Whether the target path/module/account exists in that environment.

## Patch style for fixes

When fixing a script:

1. Keep behavior changes narrow.
2. Add or improve parameter validation only where it prevents the observed failure.
3. Replace aliases with full cmdlet names.
4. Add a short verification command.
5. If the script is destructive, include a `-WhatIf` verification path.

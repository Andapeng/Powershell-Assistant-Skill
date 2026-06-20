---
name: powershell-assistant
description: Use this skill when writing, reviewing, translating, or debugging PowerShell scripts or commands for Windows PowerShell 5.1, PowerShell 7+, CI runners, Windows automation, Azure/Microsoft 365 administration, or cross-platform shell tasks. It provides a token-efficient protocol that helps agents produce correct PowerShell on the first attempt and diagnose failures quickly.
---

# PowerShell Assistant

This skill helps agents write correct PowerShell with fewer retries. Use it for
any `.ps1`, `.psm1`, `.psd1`, inline `pwsh -Command`, Windows PowerShell
command, or PowerShell-related debugging task.

## Core goals

- Produce a runnable script on the first pass.
- Avoid common AI-generated PowerShell mistakes: quoting, pipeline output,
  non-terminating errors, native command arguments, path handling, version
  incompatibilities, and incorrect object/array behavior.
- Spend tokens on the contract, constraints, and validation result instead of
  repeated rewrites.
- Make debugging evidence-driven: exact command, exact error, version, inputs,
  and smallest repro.

## First decide the execution contract

Before writing code, capture these facts. If some are unknown, choose safe
defaults and state the assumption briefly.

1. **Runtime**: Windows PowerShell 5.1, PowerShell 7+, or both.
2. **OS**: Windows-only or cross-platform.
3. **Privilege boundary**: normal user, administrator, remote session, CI agent,
   service account, constrained language mode.
4. **Inputs and outputs**: parameters, pipeline input, files, stdout/stderr,
   structured objects, exit code expectations.
5. **Failure policy**: stop on first error, collect errors, retry, dry-run, or
   best-effort.
6. **Side effects**: filesystem, registry, network, cloud APIs, processes,
   security settings.
7. **Dependencies**: built-in cmdlets only, required modules, external native
   tools, minimum versions.

Use these defaults when the user does not specify otherwise:

- Prefer PowerShell 7+ for new cross-platform scripts.
- Preserve Windows PowerShell 5.1 compatibility for Windows fleet automation
  unless the user explicitly opts into PowerShell 7+.
- Make scripts idempotent when they change state.
- Use structured objects for machine consumption and concise human messages for
  interactive use.
- Avoid extra dependencies unless the task already depends on a module/tool.

## Token-efficient workflow

1. **Contract**: summarize runtime, inputs, side effects, and failure behavior in
   one short paragraph.
2. **Skeleton**: write `#requires`, `[CmdletBinding()]`, `param()`,
   initialization, main logic, and exit behavior before filling in details.
3. **Use safe PowerShell idioms** from the checklist below.
4. **Validate locally when possible** with parser checks, sample invocation,
   PSScriptAnalyzer, or a dry-run path.
5. **Return only useful detail**: the final script, how to run it, assumptions,
   and validation performed.

Load `references/powershell-patterns.md` only when the task needs deeper
examples or a debugging checklist.

## Script template

Use this shape for non-trivial scripts:

```powershell
#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path,

    [switch]$Recurse
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resolve-ExistingPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$LiteralPath
    )

    $item = Get-Item -LiteralPath $LiteralPath -ErrorAction Stop
    return $item.FullName
}

try {
    $resolvedPath = Resolve-ExistingPath -LiteralPath $Path

    if ($PSCmdlet.ShouldProcess($resolvedPath, 'Process path')) {
        Get-ChildItem -LiteralPath $resolvedPath -Recurse:$Recurse |
            Select-Object -Property FullName, Length, LastWriteTime
    }
}
catch {
    Write-Error -ErrorRecord $_
    exit 1
}
```

Adjust the template deliberately:

- Use `#requires -Version 7.0` only when PowerShell 7 features are required.
- Omit `SupportsShouldProcess` when there are no side effects.
- For library functions/modules, throw errors instead of calling `exit`.
- For scripts used by CI/native callers, set explicit exit codes.

## Correctness checklist

### Version compatibility

- Windows PowerShell 5.1 lacks many PowerShell 7 features. Do not use `??`,
  `ForEach-Object -Parallel`, ternary `? :`, `Join-Path -AdditionalChildPath`,
  or newer cmdlet parameters unless the runtime is 7+.
- Use `[System.Runtime.InteropServices.RuntimeInformation]` and `$PSVersionTable`
  only when runtime checks are needed.
- Avoid assuming UTF-8 behavior is identical between 5.1 and 7+.

### Parameters and binding

- Put all user inputs in `param()` with `[Parameter()]`,
  `[ValidateNotNullOrEmpty()]`, `[ValidateSet()]`, or type constraints.
- Prefer `[switch]` for booleans supplied by users.
- Use splatting (`@params`) for long cmdlet/native invocations.
- Do not concatenate commands as strings and invoke them with `Invoke-Expression`.

### Quoting and strings

- Use single quotes for literals and double quotes only for interpolation.
- Use `${Name}` when interpolation touches adjacent characters:
  `"${Name}_suffix"`.
- Avoid backtick escaping for long commands; use arrays, splatting, or natural
  line breaks after pipe/comma/operator.
- Prefer here-strings for multi-line text. Remember the closing marker must
  start at column 1.

### Paths

- Use `-LiteralPath` for user-provided paths so wildcard characters are not
  interpreted.
- Use `Join-Path`, `Split-Path`, `Resolve-Path`, and `Get-Item` instead of
  manual slash concatenation.
- Quote paths when invoking native tools, but do not pre-quote values passed as
  separate array elements.

### Errors and exit codes

- Set `$ErrorActionPreference = 'Stop'` for scripts that should fail fast.
- Add `-ErrorAction Stop` to cmdlets whose failures must be caught.
- Remember `try/catch` catches terminating errors, not every non-terminating
  error unless converted.
- Check native command failures with `$LASTEXITCODE`, not only `$?`.
- In functions/modules, prefer `throw` or `Write-Error`; in top-level scripts
  used by automation, translate failure into `exit 1`.

### Objects, arrays, and pipeline

- Return objects, not formatted text, until the final display boundary.
- Avoid `Format-*` before data needs to be consumed.
- Wrap possibly-empty pipeline results with `@(...)` before using `.Count`.
- Use `$null -eq $value` rather than `$value -eq $null`.
- Know that `return` writes to the pipeline; it is not only a control-flow
  statement.
- Use `Write-Verbose`/`Write-Debug` for diagnostics and `Write-Output` only for
  intended pipeline output.

### Native commands

- Prefer argument arrays:

  ```powershell
  $arguments = @('commit', '-m', $Message)
  & git @arguments
  if ($LASTEXITCODE -ne 0) {
      throw "git failed with exit code $LASTEXITCODE"
  }
  ```

- Do not build one command-line string unless the target API explicitly requires
  a string.
- Be careful with PowerShell 5.1 versus 7 native argument passing differences.

### Security

- Never use `Invoke-Expression` for user input.
- Treat secrets as secrets: do not log them, echo them, serialize them to
  transcripts, or include them in thrown messages.
- Use `SecureString`/credential APIs only when the receiving API expects them;
  do not invent weak custom encryption.
- Validate destructive targets and support `-WhatIf` for changes.

## Debugging protocol

When fixing PowerShell, request or infer:

1. PowerShell version: `$PSVersionTable.PSVersion`.
2. OS and host: console, ISE, VS Code, CI, remoting, scheduled task.
3. Exact command/script and exact error text.
4. Values or types of relevant variables:
   `$value.GetType().FullName`, `ConvertTo-Json -Depth 5`.
5. Whether the failing command is a cmdlet, .NET call, module command, or native
   executable.

Then classify the failure:

- Parser error: quoting, braces, here-string marker, missing parenthesis.
- Binding error: wrong parameter name/type, bad pipeline input, ambiguous
  parameter set.
- Runtime cmdlet error: object missing, path issue, permission, module version.
- Native process error: argument passing, working directory, exit code,
  environment.
- Logic error: pipeline enumeration, `$null`, scope, culture/date parsing,
  formatting too early.

Fix the smallest failing layer first and rerun the cheapest validation.

## Validation commands

Use available tools in this order when possible:

```powershell
# Parse without executing
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath '.\script.ps1'),
    [ref]$tokens,
    [ref]$errors
) | Out-Null
$errors | Format-List *
if ($errors.Count -gt 0) { exit 1 }
```

```powershell
# Optional lint if PSScriptAnalyzer is available
Invoke-ScriptAnalyzer -Path .\script.ps1 -Severity Error,Warning
```

```powershell
# Exercise a safe path
.\script.ps1 -Path . -WhatIf -Verbose
```

If PowerShell is unavailable in the current environment, still check Markdown,
frontmatter, fenced code blocks, and obvious syntax traps manually.

## Response format for agents

For script-writing tasks, answer with:

1. **Assumptions**: only the assumptions that affect correctness.
2. **Script**: complete runnable PowerShell.
3. **Run**: exact invocation examples.
4. **Validation**: parser/lint/test result or what could not be run.
5. **Notes**: version or safety caveats, kept brief.

For debugging tasks, answer with:

1. **Likely cause**.
2. **Minimal fix**.
3. **Corrected code/command**.
4. **Why it failed**.
5. **Validation step**.

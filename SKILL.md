---
name: powershell-assistant
description: Use this skill when writing, reviewing, fixing, or explaining PowerShell scripts, modules, snippets, shell commands, automation, Windows administration, Microsoft 365/Azure/AD scripts, or cross-platform pwsh tasks.
---

# PowerShell Assistant

Use this skill to produce PowerShell that is correct on the first pass, easier to debug, and concise enough to save agent context.

## Fast workflow

1. Identify the target runtime:
   - Windows PowerShell 5.1 or PowerShell 7+ (`pwsh`).
   - Target OS and shell host.
   - Required modules and whether installation is allowed.
2. State assumptions only when they affect correctness.
3. Choose the smallest safe pattern:
   - Script: start from `templates/script-template.ps1`.
   - Reusable function: start from `templates/function-template.ps1`.
4. Write PowerShell with these defaults:
   - Use `[CmdletBinding()]`, explicit `param(...)`, and approved verbs for reusable functions.
   - Use `Set-StrictMode -Version Latest` in scripts unless legacy compatibility forbids it.
   - Use `-LiteralPath` for user-supplied paths.
   - Use splatting for commands with many parameters.
   - Use `try`/`catch` with `-ErrorAction Stop` for recoverable failures.
   - Return objects, not formatted text, unless the user requested display output.
5. Before finalizing, perform the PowerShell review checklist below.
6. If PowerShell is available, run `tools/Test-PowerShellScript.ps1` against generated `.ps1` or `.psm1` files.

## PowerShell review checklist

- Parameters:
  - Are required parameters marked `[Parameter(Mandatory)]`?
  - Are values validated with `ValidateSet`, `ValidateNotNullOrEmpty`, or `ValidateScript` where useful?
  - Are switches typed as `[switch]`, not `[bool]`, for CLI-style flags?
- Paths and files:
  - Is `-LiteralPath` used for external input?
  - Are encodings explicit when writing files?
  - Is `Join-Path` used instead of manual slash concatenation?
- Pipeline behavior:
  - Does the function support pipeline input only if it implements `begin/process/end` correctly?
  - Is array handling safe for zero, one, and many items? Use `@(...)` when count matters.
- Errors:
  - Are non-terminating errors converted with `-ErrorAction Stop` when caught?
  - Does `catch` preserve useful context with `$_` or `$PSItem`?
  - Is `$ErrorActionPreference` set intentionally if used?
- External commands:
  - Avoid `Invoke-Expression`.
  - Prefer native argument arrays or the call operator `&` with explicit arguments.
  - Check `$LASTEXITCODE` after native commands when failure matters.
- Compatibility:
  - Avoid PowerShell 7-only syntax when targeting Windows PowerShell 5.1.
  - Do not rely on aliases (`%`, `?`, `ls`, `curl`) in scripts.
  - Avoid locale-dependent parsing of dates, numbers, and command output.
- Security:
  - Never log secrets.
  - Avoid string-built commands.
  - Validate destructive operations and support `-WhatIf` via `SupportsShouldProcess`.

## When more detail is needed

- Authoring patterns and common traps: `docs/powershell-authoring-guide.md`
- Debugging broken scripts: `docs/debugging-playbook.md`
- Script skeleton: `templates/script-template.ps1`
- Function skeleton: `templates/function-template.ps1`
- Local preflight helper: `tools/Test-PowerShellScript.ps1`

## Output style for agents

- For small user requests, provide the script first, then a short usage example.
- For risky scripts, include assumptions and a dry-run command.
- For debugging requests, lead with the likely root cause, the minimal fix, and how to verify it.
- Keep explanations short unless the user asks for teaching material.

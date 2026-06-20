# PowerShell Assistant Skill

A portable agent skill for writing, reviewing, and debugging PowerShell scripts with fewer retries.

The goal is practical: give any coding agent a compact, reusable workflow that catches common
PowerShell mistakes before code is handed back to a user. The skill keeps the always-loaded
instructions small and moves deeper references into separate files so agents can save context tokens.

## What this skill provides

- `SKILL.md` - the small entry point agents should load when PowerShell is involved.
- `docs/powershell-authoring-guide.md` - patterns that prevent the most common script bugs.
- `docs/debugging-playbook.md` - a triage flow for broken scripts and confusing runtime errors.
- `templates/` - ready-to-copy script and function skeletons.
- `tools/Test-PowerShellScript.ps1` - a local preflight helper for syntax, AST, and optional analyzer checks.

## Use it in an agent

1. Add this repository, or the `SKILL.md` plus referenced files, to the agent's shared skills folder.
2. Tell the agent to load `SKILL.md` when it sees PowerShell, `.ps1`, `.psm1`, `.psd1`, Windows
   automation, Microsoft 365/Azure/AD automation, shell quoting issues, or cross-platform scripting.
3. For generated scripts, ask the agent to run the preflight helper when PowerShell is available:

```powershell
pwsh ./tools/Test-PowerShellScript.ps1 -Path ./path/to/script.ps1 -RunPSScriptAnalyzer
```

`-RunPSScriptAnalyzer` is optional and only runs when the `PSScriptAnalyzer` module is installed.

## Design principles

- Prefer correctness patterns over long explanations.
- Use approved verbs, advanced functions, explicit parameters, and `-LiteralPath` by default.
- Make quoting, pipeline behavior, arrays, error handling, and external process invocation explicit.
- Debug from the smallest reproducible command, then add safety checks and tests.
- Load detailed docs only when needed to keep agent context small.

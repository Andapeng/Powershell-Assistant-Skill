# PowerShell Assistant Skill

A reusable agent skill for writing, reviewing, and debugging PowerShell scripts.

PowerShell is easy to get subtly wrong: quoting rules, native command argument
passing, pipeline enumeration, non-terminating errors, path wildcards, encoding,
and Windows PowerShell 5.1 versus PowerShell 7+ differences all create expensive
retry loops. This repository packages a compact skill that helps agents create
correct scripts on the first pass and debug failures with less context.

## Contents

- `skills/powershell-assistant/SKILL.md` - the main token-efficient agent skill.
- `skills/powershell-assistant/references/powershell-patterns.md` - optional
  deeper patterns, snippets, and troubleshooting checklists.

## When to use

Use this skill whenever an agent needs to:

- write a `.ps1`, `.psm1`, `.psd1`, or inline `pwsh`/Windows PowerShell command;
- review PowerShell for correctness, portability, or safety;
- translate shell logic into PowerShell;
- debug parser errors, parameter binding failures, native command issues, CI
  failures, or version-specific behavior.

## Design goals

- Establish the execution contract before generating code.
- Prefer proven PowerShell idioms over ad hoc string assembly.
- Separate concise default guidance from longer on-demand references.
- Encourage validation with parser checks, PSScriptAnalyzer, dry runs, and
  smallest repros where available.
- Reduce token waste by avoiding repeated trial-and-error rewrites.

## Suggested agent instruction

Point agents at `skills/powershell-assistant/SKILL.md` and tell them to load the
reference file only when deeper examples or troubleshooting matrices are needed.

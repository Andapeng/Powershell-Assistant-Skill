# PowerShell Assistant Skill

一个可在不同 AI agent 中复用的 PowerShell 脚本助手技能。目标是降低 AI 编写 PowerShell 时的语法、运行时和环境假设错误，帮助一次性生成更可靠的脚本，并在调试时用更少 token 定位问题。

## 目录

```text
skills/
  powershell-assistant/
    SKILL.md
    references/
      powershell-patterns.md
```

## 能解决什么

- 生成 `.ps1`、`.psm1`、`.psd1`、CI PowerShell step、Windows/Azure/M365/AD 自动化脚本。
- 在输出前检查 PowerShell 高发错误：参数块位置、字符串插值、路径、数组、管道对象、`$LASTEXITCODE`、JSON 深度、`ShouldProcess` 等。
- 调试 parser error、parameter binding error、模块/版本问题、native command 调用问题。
- 通过“核心技能 + 按需参考手册”的结构节省上下文 token。

## 使用方式

把 `skills/powershell-assistant` 复制或链接到目标 agent 支持的技能目录中；如果目标平台没有固定技能目录，也可以把 `SKILL.md` 作为该 agent 的 PowerShell 规则文件加载。

建议触发条件：

- 用户要求写、改、解释或调试 PowerShell；
- 文件扩展名为 `.ps1`、`.psm1`、`.psd1`；
- 任务涉及 Windows 自动化、`pwsh`、PowerShell CI step、Azure/M365/AD PowerShell 模块；
- 需要把 Bash/CMD/Python 自动化迁移为 PowerShell。

## 技能设计

- `SKILL.md`：短而高密度，包含触发条件、默认假设、生成流程、正确性清单、调试流程和常用修复。
- `references/powershell-patterns.md`：较长模板和排错资料，只在复杂任务或调试时读取，避免每次都占用上下文。

## 推荐验证

生成或修改脚本后，优先做 parser check：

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

如果安装了 PSScriptAnalyzer：

```powershell
Invoke-ScriptAnalyzer -Path ./script.ps1 -Severity Warning,Error
```

## 维护原则

- 主技能文件保持精简，优先放“必须总是遵守”的规则。
- 模板、示例、长表格放到 `references/`。
- 默认兼容 Windows PowerShell 5.1；只有任务明确需要时才使用 PowerShell 7+ 特性。
- 对删除、覆盖、权限提升、远程执行等高风险操作，必须要求明确意图或使用 `-WhatIf`/`ShouldProcess`。

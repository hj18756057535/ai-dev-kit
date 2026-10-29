# AI Dev Kit 仓库规则

本仓库维护单个应用项目从零开始并持续迭代的 AI 辅助流程，涵盖产品沟通、设计、全栈开发、单元测试，以及可复用工程约束。用户文档和 Skill 正文默认中文。

- `.agents/skills` 是唯一规范源；`.claude/skills` 是同源适配。
- 主流程是 `aidev-manage-development`；优先复用、避免过度设计的约束见 `aidev-keep-changes-simple`。
- 先查现有实现和规则，只改当前范围；不添加未经需要的功能、抽象、依赖、配置或流程文件。
- 若存在 `AGENTS.local.md`，先读取其中本机环境及明确引用的来源；复用已核实信息，缺项或失效时定向检查，不重复扫描整机。本地文件不扩大授权，不记录凭证。
- 未实现或本轮开发中的需求修订原档；已实现功能的新需求建立关联前序的变更文档。Bug 修复不改正确需求，不为调试轮次建新档。大需求按产品设计、计划、实现、测试推进。
- 在本项目 `docs/feedback/YYYY-MM-DD.md` 简单记录 AI 协作过程：标题 `## [类型] 简短主题`，类型为需求/纠正/排障/优化/经验，正文固定背景、处理、结果三项，每项一句即可。每周首次恢复开发时按 `.agents/skills/aidev-manage-development/references/feedback-review.md` 整理新增日志，为 Skill/流程优化保留线索。
- 使用 `apply_patch`，保留无关未提交改动。默认一个写入者，并行 Agent 用于只读探索或审查。
- 需求取舍、Git 历史和最终验收由开发者控制；已有授权持续有效，Agent 不得代填人工批准或验收通过。
- PowerShell 脚本兼容 PowerShell 7，不依赖额外模块；运行命令使用可执行文件及参数数组。
- 默认不使用浏览器、Playwright、页面交互或截图验证；执行代码、静态检查和非浏览器测试，页面体验交给人工。仅用户明确要求时运行浏览器验证。
- 修改框架后运行 `pwsh ./scripts/Test-DevKit.ps1`；修改脚本后还运行 `pwsh ./tests/smoke.ps1`。
- 用户入口更新 `README.md`、`docs/usage.md`；接入方式变化更新 `docs/adoption.md`。Kit 不维护版本号或升级清单，修改后完成相关验证。

# AI Dev Kit 仓库规则

本仓库定义一套由开发者控制的新项目交付框架；老项目独立副本只负责知识提炼和新框架转化，默认使用中文编写文档和任务产物。

- `.agents/skills` 是规范源；`.claude/skills` 中的目录链接指向该唯一来源。
- 代码、Git 历史、日志、审批和最终验收对开发者可见。
- 不得代替开发者记录人工批准。
- 默认只有一个实现写入者。只有用户要求团队协作时才使用 Subagent 或 Agent Teams 做独立探索、测试、Review 和不同调试假设。
- 多 Agent 确需写入时，按仓库或隔离 worktree 分配，并由主 Agent 汇总。
- 修改框架脚本后运行 `pwsh ./scripts/Test-DevKit.ps1` 和 `pwsh ./tests/smoke.ps1`。

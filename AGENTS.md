# AI Dev Kit 仓库规则

## 目的

维护一套本地可检查的 AI 辅助软件交付框架：新项目以开发计划、关键约束、自测和人工交接为主线；老项目独立副本用于知识提炼和新框架转化。默认使用中文编写用户文档、Skill 正文和任务模板。

## 工作约定

- 需求、Git 历史、调试、审批和最终验收由开发者控制。
- `.agents/skills` 是跨工具工作流的唯一规范源。
- Codex 专用 Agent 放在 `.codex/agents`，Claude 适配放在 `.claude`。
- 仓库编辑使用 `apply_patch`，不覆盖无关用户改动。
- PowerShell 脚本不得依赖额外模块，并兼容 PowerShell 7。
- 命令使用“可执行文件 + 参数数组”表示，不执行任意 Shell 字符串。
- Agent 不得代替人类记录审批通过；只有 `Set-DevTaskApproval.ps1` 可以记录开发者明确决定。
- 实现默认只有一个写入者；并行 Agent 用于只读探索、测试、Review 或日志分析，写入工作按仓库或 worktree 隔离。
- 老项目路线默认只形成知识与转化交接包；后续实现切换到独立的新项目任务。
- Core、产品 Profile 和客户 Extension 分层版本化；不得用客户长期分支污染 Core。
- 同一版本的托管内容修改仅用于 feature 分支试验；合并或发布前更新相应 manifest 版本并完成验证。

## 验证

修改框架文件后运行：

```powershell
pwsh ./scripts/Test-DevKit.ps1
```

修改任务脚本时还要运行：

```powershell
pwsh ./tests/smoke.ps1
```

## 文档

- 用户命令或目录结构变化时更新 `README.md`。
- 工作区安装或同步方式变化时更新 `docs/adoption.md`。
- 流程细节放在 Skill 和 `docs/workflows`，不要把本文件写成长操作手册。

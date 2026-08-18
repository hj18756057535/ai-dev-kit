# 工作区交付规则

使用 `.claude/skills` 中安装的 AI Dev Kit 工作流，默认使用中文沟通和编写任务文档。

- 从 `.agent-work/<TASK-ID>/task.json` 恢复任务；新项目先读同目录 `WORKFLOW.md`。
- 先读工作区 `AGENTS.md`、可选的 `AGENTS.local.md`，再读每个业务仓库的 `CLAUDE.md` / `AGENTS.md` 和本地规则。
- 同时读取 `.devkit/active-context.md`，应用当前锁定的框架、产品 Profile 和客户/项目 Extension 规则。
- 当前分支和环境必须动态确认，不根据目录名猜测。
- Agent 不得代替人类记录批准。
- 新项目按 `TECHNICAL-PROFILE.md` 选择契约、Schema、Java 后端和数据访问 Skill；项目规则仍是具体技术约定的事实源。
- 默认只有一个主要实现写入者。只有用户要求团队协作时才使用 Subagent 或 Agent Teams 做独立探索、测试、Review 或调试假设。
- 并行写入必须按仓库或隔离 worktree 分区，禁止并发编辑同一文件。
- 老项目只在独立副本中提炼知识和目标框架转化包；后续实现切换到新项目流程。
- 破坏性迁移、依赖新增、API 破坏、提交、合并、部署和最终验收由开发者控制。

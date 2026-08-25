# 工作区交付规则

## 范围

本工作区通过 AI Dev Kit 任务产物协调独立的需求、后端和前端仓库。默认使用中文沟通和编写任务文档。

## 规则加载顺序

- 开始任务前读取工作区 `AGENTS.md`、可选的 `AGENTS.local.md`，以及本地文件引用的共享规则和项目登记表。
- 工作区 `.agents/skills`、`.codex/agents` 是工具发现入口，只保存中央发布版、Profile/Extension 和启用子仓库资源的链接或受管薄适配器；不得在这里修改规范正文。
- 后端、前端子仓库继续拥有自己的 `.agents/skills`、`.codex/agents`、`.claude/skills` 和 `.claude/agents`；同步后根会话可以发现它们，但使用前仍要读取来源仓库规则并确认适用范围。
- 读取 `.devkit/active-context.md`，确认当前锁定的框架版本、产品 Profile 和客户/项目 Extensions；它们不能覆盖核心审批与安全门禁。
- 进入任一业务仓库前，继续读取该仓库自己的 `AGENTS.md`、`AGENTS.local.md` 或 `CLAUDE.md`。
- 项目规则负责模块边界、技术栈和构建命令；本地规则负责当前机器路径和个人偏好。两者都不能绕过本文件的审批、安全和验证门禁。
- 当前分支、HEAD、远端和 dirty 状态必须动态确认，不根据目录名或登记快照推断。
- 创建任务前确认 `.devkit/devkit.lock.json` 与当前框架和 Pack 一致；未经同步不得悄悄切换版本。

## 必须执行的流程

- 从 `.agent-work/<TASK-ID>/task.json` 恢复任务；新项目同时先读任务目录中的 `WORKFLOW.md`。
- 跨仓规划前使用 `$analyze-cross-repo-requirement`。
- 新项目或新模块使用 `$deliver-new-project`。
- 老项目独立副本的知识提炼和新框架转化使用 `$modernize-legacy-project`；形成交接包后切换到 `$deliver-new-project`。
- 请求人工验收前使用 `$review-and-verify-change`。
- 新项目设计按需使用 `$design-api-contract` 和 `$evolve-database-schema`。
- 查询、生成或集成既有 Swagger/OpenAPI 文档时使用 `$consume-openapi-contract`；不得把文档或凭证无选择地写进任务上下文。
- 已批准的 Java/Spring/MyBatis 切片使用 `$develop-java-spring-mybatis`；查询、分页、Join 或批量访问使用 `$optimize-data-access`。
- 已批准的 Vue 3 + TypeScript 前端切片使用 `$develop-vue-typescript-frontend`；用户文案、locale 资源和本地化交互使用 `$manage-frontend-i18n`。
- Figma 是批准的设计来源时使用 `$implement-ui-from-figma`，保存节点到代码映射和可复现视觉证据。

## 人工门禁

- Agent 不能代替人类把 `task.json` 审批记录为 `approved`。
- spec、design 和 plan 未批准前，不进入大规模实现。
- 破坏性迁移、公共 API 破坏、安全边界变化、新生产依赖、部署或合并前必须得到开发者明确授权。
- 最终调试、验收、提交、合并和部署决定属于开发者。

## Agent 协作

- 默认由主 Agent 作为实现写入者。
- 只有用户要求子 Agent 或团队协作时，才委派独立的只读探索、测试分析、Review 或日志分析。
- 不允许多个 Agent 并发修改同一文件。
- 确需并行写入时，按互不重叠的仓库或隔离 worktree 分配，并由主 Agent 汇总。
- 共享事实写入当前任务目录，不依赖聊天历史作为状态。

## 证据

- 引用需求路径和版本。
- 在 `CHANGES.md` 记录仓库和文件改动。
- 在 `TEST-REPORT.md` 记录命令、退出码、环境假设和证据路径。
- 在 `REVIEW.md` 按严重级别记录 Finding。
- 老项目转化前必须确认独立副本，并完成 `LEGACY-BASELINE.md`、`LEGACY-KNOWLEDGE.md` 和 `TRANSFORMATION-BRIEF.md`。

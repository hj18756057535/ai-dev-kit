# AI Dev Kit

面向开发团队的本地 AI Agent 工程框架。它不接管 Git、IDE、日志或最终合并权，而是把“需求分析、设计、编码、测试、Review、验收”变成一套开发者可见、可调试、可追溯的流程。

框架同时支持两条路线：

| 路线 | 入口 Skill | 核心策略 |
|---|---|---|
| 新项目 / 新模块 | `$deliver-new-project` | 需求盘点 → Spec 审批 → Design 审批 → Plan 审批 → 纵向切片 → Review → 人工验收 |
| 老项目转化 | `$modernize-legacy-project` | 独立副本 → 现状基线 → 知识提炼 → 重构建议 → 目标框架映射 → 转交新项目流程 |

两条路线共享 `$analyze-cross-repo-requirement` 和 `$review-and-verify-change`。产品需求、后端和前端可以分别位于不同 Git 仓库。

框架采用三层版本模型：中央 AI Dev Kit Core + 一个标准产品 Profile + 零个或多个客户/项目 Extensions。工作区通过 `.devkit/devkit.lock.json` 锁定精确版本和内容哈希，不为每个客户建立长期 Dev Kit 分支。

新项目路线还提供第一批可组合工程 Skills：

| Skill | 用途 |
|---|---|
| `$design-api-contract` | API、前后端、RPC/Feign、事件和外部调用契约 |
| `$consume-openapi-contract` | Swagger 2.0/OpenAPI 3.x 查询、类型或客户端生成、差异与调用方集成 |
| `$evolve-database-schema` | 初始 Schema、增量迁移、约束、索引和兼容发布 |
| `$develop-java-spring-mybatis` | Java、Spring、MyBatis/MyBatis-Plus 后端纵向切片 |
| `$optimize-data-access` | N+1、循环查库、分页、Join 和批量数据访问 |
| `$develop-vue-typescript-frontend` | 现代 Vue 3 + TypeScript 页面、组件、状态、路由、权限、API 集成和测试 |
| `$implement-ui-from-figma` | Figma 节点、变量、组件映射、资源到前端实现及视觉验收 |
| `$manage-frontend-i18n` | 多语言资源、命名空间、本地化格式、布局适应和一致性验证 |

这些 Skill 只提供跨项目工程底线；业务仓库自己的 `AGENTS.md` / `CLAUDE.md` 继续决定响应包装、模块边界、工具类、表前缀和构建命令。

## 设计原则

- 人负责目标、取舍、审批、调试和最终验收；Agent 负责高强度分析、实现和证据整理。
- 所有任务先落盘到 `.agent-work/<TASK-ID>/`，不能只存在于聊天上下文。
- Spec、Design、Plan 未经人工审批，不进入大规模编码。
- 主 Agent 默认负责写代码；并行 Agent 优先做探索、测试、Review 和日志分析，避免多人同时修改同一文件。
- 老项目路线只负责从独立副本提炼知识和形成转化包；后续实现统一进入新项目流程。
- “测试通过”必须附带可复现命令、退出码和日志位置。
- 产品和客户差异进入独立 Pack；跨项目验证后的通用能力才通过短期 feature 分支回馈 Core。

## 推荐工作区

`ai-dev-kit` 不再放进业务工作区，也不把整套 Core 资源复制到每个项目。框架源码和版本化发布目录独立保存，业务工作区只保留标准发现入口、链接、配置和任务证据：

```text
D:/ai-develop/
├── ai-dev-kit/                         # 框架源码 Git；只在开发 Dev Kit 时修改
└── ai-dev-kit-releases/
    └── 0.4.0/                          # 业务项目锁定的发布版 checkout

D:/projects/project-workspace/
├── AGENTS.md                           # Codex/跨工具薄入口
├── CLAUDE.md                           # 导入 AGENTS.md，只放 Claude 补充
├── .agents/skills/                     # Core、Pack、子仓库 Skill 的目录链接
├── .codex/agents/                      # Core、子仓库 Codex Agent 的文件适配器
├── .claude/skills/                     # 指向同一 Skill 正文的链接
├── .claude/agents/                     # Core、子仓库 Claude Agent 的文件适配器
├── .devkit/devkit.config.json          # 仓库路径、AI 资源汇聚和质量门
├── .devkit/devkit.lock.json            # 锁定 Core/Profile/Extension 版本与哈希
├── .agent-work/                        # 跨仓任务过程和验收证据
├── requirements/                       # 产品需求 Git
├── backend/                            # 后端 Git，保留自己的 AI 规则与资源
└── frontend/                           # 前端 Git，保留自己的 AI 规则与资源
```

工作区根目录是 Codex 或 Claude Code 的统一启动目录。同步脚本把启用子仓库的 `.agents/skills`、`.codex/agents`、`.claude/skills` 和 `.claude/agents` 汇聚到根发现目录；来源文件仍留在子仓库，正文只维护一份。

## 快速开始

准备一个已发布 Tag 的独立 checkout，并把它放在业务工作区之外。下面以本机发布目录为例：

```powershell
$devKitPath = 'D:/ai-develop/ai-dev-kit-releases/0.4.0'
pwsh "$devKitPath/scripts/New-DevWorkspace.ps1" `
  -WorkspacePath . `
  -RequirementsPath requirements `
  -BackendPath backend `
  -FrontendPath frontend
```

这个命令不会创建或改写业务仓库，只会创建工作区控制文件、Agent 适配器、`AGENTS.local.example.md` 和 `.agent-work`。已有的 `AGENTS.md`、`CLAUDE.md` 或配置不会被覆盖，除非显式传入 `-Force`。

复制本地环境模板并填写 JDK、Maven、Python、共享规则和项目登记表路径：

```powershell
Copy-Item -LiteralPath AGENTS.local.example.md -Destination AGENTS.local.md
```

检查工作区：

```powershell
pwsh "$devKitPath/scripts/Test-DevWorkspace.ps1" -WorkspacePath .
```

初始化会锁定当前框架和 `base` Profile，并生成：

- `.devkit/devkit.lock.json`：框架、Profile、Extensions 的版本和内容哈希；
- `.devkit/active-context.md`：当前真正生效、供 Agent 读取的组合规则。

标准产品和客户规则使用独立 Pack。创建方式与版本策略见 [框架版本与 Pack](docs/versioning-and-packs.md)。

创建新项目任务：

```powershell
pwsh "$devKitPath/scripts/Start-DevTask.ps1" `
  -WorkspacePath . `
  -TaskId PROJ-001 `
  -Title "供应商管理一期" `
  -Track new-project `
  -RequirementSource "requirements/docs/PROJ-001.md"
```

在单独拉取的老项目副本工作区中创建转化任务：

```powershell
pwsh "$devKitPath/scripts/Start-DevTask.ps1" `
  -WorkspacePath . `
  -TaskId REFACTOR-001 `
  -Title "订单结算模块知识提炼与新框架转化" `
  -Track legacy-modernization `
  -RequirementSource "requirements/refactor/REFACTOR-001.md"
```

随后从工作区根目录启动 Codex 或 Claude Code，并明确调用对应 Skill。示例：

```text
使用 $analyze-cross-repo-requirement 分析 PROJ-001，先完成 SPEC.md，不要开始编码。
```

```text
使用 $modernize-legacy-project 执行 REFACTOR-001。确认这是独立副本，先建立基线、提炼知识并给出重构建议；不要大规模改写代码。
```

两种任务都会自动生成中文 `WORKFLOW.md`。随时查看当前阶段和下一步：

```powershell
pwsh "$devKitPath/scripts/Get-DevTaskStatus.ps1" `
  -WorkspacePath . `
  -TaskId PROJ-001
```

## 审批和质量门

Agent 不能代替人类审批。阅读任务目录中的产物后，由开发者记录审批：

```powershell
pwsh "$devKitPath/scripts/Set-DevTaskApproval.ps1" `
  -TaskPath ./.agent-work/PROJ-001 `
  -Gate spec `
  -Status approved `
  -ApprovedBy "developer-name"
```

在 `.devkit/devkit.config.json` 中启用适合项目技术栈的质量门，然后执行：

```powershell
pwsh "$devKitPath/scripts/Invoke-DevQualityGates.ps1" `
  -WorkspacePath . `
  -TaskId PROJ-001
```

验证某个阶段是否可以继续：

```powershell
pwsh "$devKitPath/scripts/Test-DevTask.ps1" `
  -TaskPath ./.agent-work/PROJ-001 `
  -ReadyFor implementation
```

完整接入方式见 [docs/adoption.md](docs/adoption.md)，版本/Profile/Extension 设计见 [docs/versioning-and-packs.md](docs/versioning-and-packs.md)，新项目完整阶段图和退出条件见 [docs/workflows/new-project.md](docs/workflows/new-project.md)，老项目路线见 [docs/workflows/legacy-modernization.md](docs/workflows/legacy-modernization.md)，开源方法与本框架的对应关系见 [docs/methodology.md](docs/methodology.md)。

## 工具兼容

- Codex：原生读取工作区 `AGENTS.md`、`.agents/skills`、`.codex/agents`。
- Claude Code：原生读取 `CLAUDE.md`、`.claude/skills`、`.claude/agents`；每个 `.claude/skills/<name>` 链接到 `.agents/skills/<name>`，因此 Skill 只维护一份。Agent Teams 为可选能力，不是框架正确性的前提。
- 其他支持 Agent Skills 标准的工具：可直接复用 `.agents/skills` 中的工作流内容。

先从一个真实但低风险的新需求和一个边界清晰的老模块试点。跑完一轮后，再把团队的 Java、数据库、前端和发布规范补进模板中的技术画像与质量门。

# 团队接入指南

## 1. 选择工作区边界

把需求、后端、前端和 `ai-dev-kit` 放在同一个父目录最简单。这个父目录是 Agent 的启动目录，不要求它本身是 Git 仓库。

如果仓库不能移动，也可以在 `.devkit/devkit.config.json` 中使用相对或绝对路径。相对路径一律相对于工作区根目录解析。

## 2. 初始化

运行 `scripts/New-DevWorkspace.ps1`。脚本会：

- 创建 `.devkit/devkit.config.json` 和 `.agent-work`；
- 创建 `.devkit/devkit.lock.json` 和 `.devkit/active-context.md`，锁定当前 Core 与 `base` Profile；
- 把标准 Skills 同步到 `.agents/skills`，并从 `.claude/skills` 建立指向它们的目录链接；
- 安装只读专职 Agent；
- 安装工作区版 `AGENTS.md` 和 `CLAUDE.md`。

它不会 clone 仓库、安装依赖、提交代码或更改业务文件。

初始化还会生成 `AGENTS.local.example.md`。每个开发者复制为 `AGENTS.local.md`，记录本机 JDK、Maven、Node、Python、WSL、共享个人规则和项目登记表的绝对路径。不要把密码、Token、客户数据写入其中；如果工作区本身是 Git 仓库，应忽略 `AGENTS.local.md`。

## 3. 配置仓库

编辑 `.devkit/devkit.config.json`：

- `framework.version` 必须与中央 Dev Kit checkout 的 `devkit.manifest.json` 一致；
- `framework.profile` 选择一个标准产品 Profile；
- `framework.extensions` 按顺序列出客户或项目扩展及其精确版本；
- `repositories` 指向需求、后端和前端仓；
- `qualityGates` 使用 `executable` + `arguments`，不要写整段 shell 字符串；
- 只在本机验证命令无误后把 `enabled` 改成 `true`；
- `required: true` 的质量门失败会使整次验证失败。

典型 Java / Node 示例已在默认配置里，但默认禁用，避免猜错 Maven、Gradle、npm、pnpm 或项目脚本。

质量门的 `executable` 可以使用 `AGENTS.local.md` 中验证过的绝对路径。例如 Windows 上 Maven 不在 PATH 时，直接配置 `C:\\tools\\apache-maven\\bin\\mvn.cmd`，不要让 Agent永久修改系统 PATH 或全局 JDK。

创建新项目任务后，在 `TECHNICAL-PROFILE.md` 中记录实际技术栈和适用的工程 Skill。Java/Spring/MyBatis 项目可以选择 `$develop-java-spring-mybatis`；Vue 3 + TypeScript 前端可以选择 `$develop-vue-typescript-frontend`，Figma 是设计来源时叠加 `$implement-ui-from-figma`，涉及多语言时叠加 `$manage-frontend-i18n`；涉及 API 设计、既有 Swagger/OpenAPI 消费、Schema 或高风险查询时分别叠加 `$design-api-contract`、`$consume-openapi-contract`、`$evolve-database-schema`、`$optimize-data-access`。没有仓库证据时不要预先选择或虚构技术栈。

Figma 连接方式属于开发者本机或组织工具配置，不把 OAuth、Token 或客户端专用设置提交到 Core。Skill 在不同工具中按能力发现设计上下文、变量、组件映射、资源和截图；连接器不可用时使用经评审的设计交接包。Swagger/OpenAPI 同样把来源、规范版本、指纹和生成器支持矩阵记录在技术画像中，不因为官方发布了新版本就假设项目工具链已经兼容。

从老前端提炼能力时只继承经过验证的业务、交互、契约、组件责任和质量经验。新项目的 Vue、TypeScript、构建工具、UI、状态和测试版本应在 Design 阶段根据官方支持状态和生态兼容性重新选择，锁定精确依赖；不要复制老项目 `package.json`、宽松 `tsconfig`、禁用规则、固定代理地址或历史构建参数。

## 4. 增加项目规则

框架规则只描述交付方法。具体项目还应在各业务仓库的 `AGENTS.md` / `CLAUDE.md` 中说明：

- 构建和测试命令；
- 目录边界和模块所有权；
- 数据库迁移规则；
- API 兼容策略；
- 日志和观测规范；
- 禁止修改的生成代码或供应商目录。

不要把长流程重复粘贴进这些文件；把可复用流程做成 Skill。

项目规则优先提供项目事实，例如响应包装、基础实体、事务切面、表前缀、框架工具类和构建命令；框架 Skill 提供跨项目的交付底线。两者冲突时不能用通用 Skill 覆盖项目事实，也不能用项目规则绕过人工审批、安全和验证门禁。

## 5. 选择试点

新项目方向选择一个可以在 1～2 周内形成端到端纵向切片的需求。老项目方向先单独拉取一个副本，选择边界明确、知识价值高且能够复现的模块；先做知识提炼和转化建议，不直接承担整库改写。不要把第一次试点放在核心账务、不可逆数据库迁移或大爆炸式框架升级上。

创建新项目任务后，先读任务目录中的 `WORKFLOW.md`；不确定当前阶段时运行 `Get-DevTaskStatus.ps1`。它会显示审批状态、质量状态和下一条建议提示。

老项目任务获批后不要继续扩充第二套开发流程。新建 `new-project` 任务，并把老任务的 `TRANSFORMATION-BRIEF.md` 作为需求来源；后续实现统一使用新项目阶段和工程 Skills。

## 6. 更新框架

升级 `ai-dev-kit`、产品 Profile 或客户 Extension 时，先显式修改配置中的版本，再在工作区执行：

```powershell
pwsh ./ai-dev-kit/scripts/Sync-DevKitAdapters.ps1 -WorkspacePath .
```

同步会更新 Core 托管的 Skills 和专职 Agent，把 Profile/Extension Skills 以目录链接接入，并重新生成锁文件和生效上下文。它不覆盖工作区根部已有的 `AGENTS.md`、`CLAUDE.md`、`devkit.config.json` 或名称不冲突的工作区本地 Skill。旧版工作区如果已经存在复制版 `.claude/skills/<name>`，使用 `-ReplaceClaudeSkillAdapters`；脚本会先备份再替换成链接。

```powershell
pwsh ./ai-dev-kit/scripts/Sync-DevKitAdapters.ps1 `
  -WorkspacePath . `
  -ReplaceClaudeSkillAdapters
```

脚本优先创建真正的 SymbolicLink。Windows 未开启 Developer Mode 或没有符号链接权限时，会退化成 NTFS Junction，仍然只维护 `.agents/skills` 一份内容；如果团队要求 Git 中必须保存真正的符号链接，启用 Developer Mode 后增加 `-RequireSymbolicLinks`。

同一版本的源内容发生变化时同步会拒绝，避免发布物静默漂移。仅在框架 feature 分支本地开发且已经审阅变化时使用 `-AcceptSourceChanges`；正式发布应提升版本。完整策略见 [versioning-and-packs.md](versioning-and-packs.md)。

## 7. Claude Code Agent Teams

Agent Teams 是可选加速方式。启用前确认本机 Claude Code 版本和组织策略，再设置 `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`。推荐把它用于跨层探索、独立 Review 和不同调试假设；同文件或强顺序任务仍由一个主会话完成。

## 8. 推广节奏

建议用三轮完成团队化：

1. 试点：记录每次 Agent 误判、人工介入点和缺失命令。
2. 固化：把重复纠正写入项目规则、技术画像或质量门。
3. 复制：由另一名开发者在没有口头提示的情况下跑同类任务，用产物质量检验框架是否真的可复用。

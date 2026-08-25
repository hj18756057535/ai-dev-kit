# 团队接入指南

## 1. 选择安装层和工作区边界

把 AI Dev Kit 源码仓库和业务工作区分开。正式项目应锁定一个发布 Tag 的独立 checkout，例如：

```text
D:/ai-develop/ai-dev-kit-releases/0.4.0/
D:/projects/account-center/
```

`account-center` 是 Agent 的统一启动目录，不要求本身是 Git 仓库；需求、后端和前端仍然是独立 Git 子目录。不要再把 `ai-dev-kit` clone 到每个工作区。

如果仓库不能移动，可以在 `.devkit/devkit.config.json` 中使用相对或绝对路径。相对路径一律相对于工作区根目录解析。`devKitPath` 必须指向当前锁定发布版，不能长期指向会持续变化的 `main` 工作树。

## 2. 初始化

从锁定发布目录运行初始化脚本：

```powershell
$devKitPath = 'D:/ai-develop/ai-dev-kit-releases/0.4.0'
pwsh "$devKitPath/scripts/New-DevWorkspace.ps1" -WorkspacePath .
```

脚本会：

- 创建 `.devkit/devkit.config.json` 和 `.agent-work`；
- 创建 `.devkit/devkit.lock.json` 和 `.devkit/active-context.md`，锁定当前 Core 与 `base` Profile；
- 把 Core、Profile/Extension 和启用子仓库的 Skills 以目录链接汇聚到 `.agents/skills`，并为 Claude 建立同源链接；
- 把 Core 与启用子仓库的专职 Agent 以文件链接或受管薄适配器汇聚到工具发现目录；
- 安装工作区版 `AGENTS.md` 和 `CLAUDE.md`。

它不会 clone 仓库、安装依赖、提交代码或更改业务文件。

初始化还会生成 `AGENTS.local.example.md`。每个开发者复制为 `AGENTS.local.md`，记录本机 JDK、Maven、Node、Python、WSL、共享个人规则和项目登记表的绝对路径。不要把密码、Token、客户数据写入其中；如果工作区本身是 Git 仓库，应忽略 `AGENTS.local.md`。

## 3. 配置仓库

编辑 `.devkit/devkit.config.json`：

- `framework.version` 必须与中央 Dev Kit checkout 的 `devkit.manifest.json` 一致；
- `framework.profile` 选择一个标准产品 Profile；
- `framework.extensions` 按顺序列出客户或项目扩展及其精确版本；
- `repositories` 指向需求、后端和前端仓；
- `repositories.<name>.aiResources` 控制是否把该子仓库的 Skill/Agent 汇聚到工作区根；新模板默认后端、前端启用，需求仓关闭；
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

## 6. 更新框架和工作区适配器

升级时先准备新的不可变发布目录，例如 `D:/ai-develop/ai-dev-kit-releases/0.5.0`，再显式修改 `devKitPath`、Core/Profile/Extension 版本。随后从目标发布目录运行：

```powershell
$devKitPath = 'D:/ai-develop/ai-dev-kit-releases/0.5.0'
pwsh "$devKitPath/scripts/Sync-DevKitAdapters.ps1" -WorkspacePath .
```

同步不会复制 Core Skill 正文。它会：

- 把 Core 与 Pack Skill 链接到工作区 `.agents/skills`；
- 扫描所有未设置 `aiResources: false` 的仓库，把子仓库 AI 资源链接到根发现目录；
- 为 Claude 建立指向同一 Skill 的适配链接；
- 重新生成锁文件、生效上下文和 `.devkit/adapter-manifest.json`；
- 保留名称不冲突的工作区本地 Skill/Agent。

从旧的复制模型迁移时，内容与发布源一致的 Core 副本会自动替换为链接。被本地修改过的副本不会静默覆盖；确认后使用下面的命令，脚本会先备份再替换：

```powershell
pwsh "$devKitPath/scripts/Sync-DevKitAdapters.ps1" `
  -WorkspacePath . `
  -ReplaceManagedCopies `
  -ReplaceClaudeSkillAdapters
```

Skill 目录优先创建 SymbolicLink；Windows 没有权限时退化为 NTFS Junction，仍然保持零复制。Agent 是单文件：优先 SymbolicLink，同盘可退化为 HardLink；跨盘且没有符号链接权限时才使用清单管理的小型适配副本。团队要求完全零复制时启用 Windows Developer Mode，并增加 `-RequireSymbolicLinks`。

子仓库资源与 Core/Profile/Extension/其他子仓库不得使用相同 Skill 名或 Agent 标识。发生冲突时同步直接停止，不会猜测优先级或覆盖来源。

同一版本的源内容发生变化时同步会拒绝，避免发布物静默漂移。仅在框架 feature 分支本地开发且已经审阅变化时使用 `-AcceptSourceChanges`；正式发布应提升版本。完整策略见 [versioning-and-packs.md](versioning-and-packs.md)。

## 7. Claude Code Agent Teams

Agent Teams 是可选加速方式。启用前确认本机 Claude Code 版本和组织策略，再设置 `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`。推荐把它用于跨层探索、独立 Review 和不同调试假设；同文件或强顺序任务仍由一个主会话完成。

## 8. 推广节奏

建议用三轮完成团队化：

1. 试点：记录每次 Agent 误判、人工介入点和缺失命令。
2. 固化：把重复纠正写入项目规则、技术画像或质量门。
3. 复制：由另一名开发者在没有口头提示的情况下跑同类任务，用产物质量检验框架是否真的可复用。

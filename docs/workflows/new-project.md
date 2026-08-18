# 新项目交付路线

新项目只有一个主入口：先创建任务，然后始终围绕 `.agent-work/<TASK-ID>/` 推进。任务目录中的 `WORKFLOW.md` 是开发者导航，`task.json` 是审批状态事实源，`Get-DevTaskStatus.ps1` 随时告诉开发者当前阶段和下一步。

```mermaid
flowchart TD
    A["0. 准备工作区和本机环境"] --> B["1. 需求接入与仓库盘点"]
    B --> C["2. 可测试规格"]
    C --> G1{"人工批准 Spec?"}
    G1 -->|要求修改| B
    G1 -->|批准| D["3. 技术设计"]
    D --> G2{"人工批准 Design?"}
    G2 -->|要求修改| D
    G2 -->|批准| E["4. 纵向切片计划"]
    E --> G3{"人工批准 Plan?"}
    G3 -->|要求修改| E
    G3 -->|批准| F["5. 分片开发和定向测试"]
    F --> R["6. 独立 Review 和质量门"]
    R -->|发现问题| F
    R -->|证据完整| H["7. 开发者调试和人工验收"]
```

## 阶段和退出条件

| 阶段 | Agent 做什么 | 开发者做什么 | 产物 | 退出条件 |
|---|---|---|---|---|
| 0. 工作区准备 | 安装 Skill、读取本地和项目规则、验证仓库路径 | 填写本机工具绝对路径和质量门 | `AGENTS.local.md`、`.devkit/devkit.config.json` | 工作区校验通过 |
| 1. 需求接入 | 记录需求 Git 版本，盘点前后端、数据和运行依赖 | 回答阻塞性业务问题 | `REQUIREMENT.md`、`DISCOVERY.md` | 来源、范围、未知项可追溯 |
| 2. 可测试规格 | 把需求转成场景、边界、错误和验收标准 | 审阅并批准/退回 Spec | `SPEC.md` | 每条标准都有验证方式，spec 已批准 |
| 3. 技术设计 | 设计边界、API、Schema、安全、观测和回滚 | 审阅技术取舍和风险 | `DESIGN.md`、`TECHNICAL-PROFILE.md` | design 已批准 |
| 4. 实施计划 | 按端到端结果拆纵向切片 | 检查任务大小、依赖和回滚 | `PLAN.md`、`TASKS.md`、`DECISIONS.md` | plan 已批准 |
| 5. 开发 | 单写入者逐片实现、补测试、运行定向验证 | 调试当前切片关键路径 | Git diff、`CHANGES.md` | 每片可独立验证和回滚 |
| 6. Review/验证 | 独立追踪 diff、修复 Finding、运行质量门 | 决定残余风险 | `REVIEW.md`、`TEST-REPORT.md`、`evidence/` | 必选质量门通过或有明确风险决定 |
| 7. 人工验收 | 整理证据和人工检查步骤 | 亲自复现、业务验收，决定提交/合并/发布 | `ACCEPTANCE.md` | acceptance 由开发者批准 |

## 为什么必须纵向切片

第一片应该是一条真正能运行的最薄业务链路，例如：一个页面或调用方 → 一个 API → 一项业务行为 → 必要数据 → 测试和日志。不要先分别“建完所有表”“写完所有后端”“搭完所有页面”，因为这种横向大层在很长时间内都无法端到端验收。

## 工程 Skill 路由

- API、前后端、Feign/RPC 或事件契约：`$design-api-contract`。
- 查询、生成或集成既有 Swagger 2.0/OpenAPI 3.x 契约：`$consume-openapi-contract`。
- 初始建模、表结构、索引和迁移：`$evolve-database-schema`。
- Java + Spring + MyBatis/MyBatis-Plus 后端切片：`$develop-java-spring-mybatis`。
- 列表、分页、批量查询、Join、N+1 和慢查询：`$optimize-data-access`。
- Vue 3 + TypeScript 页面、组件、状态、路由、权限和 API 集成：`$develop-vue-typescript-frontend`。
- Figma 设计节点、变量、组件、资源还原和视觉验收：`$implement-ui-from-figma`。
- 用户文案、多语言资源、日期/数字/金额格式和本地化布局：`$manage-frontend-i18n`。

在 `TECHNICAL-PROFILE.md` 中记录实际采用的 Skill。业务仓库自己的规则负责响应包装、模块边界、工具类、表前缀和构建命令；通用 Skill 不覆盖项目事实。

## 状态与回退

需求变化导致验收标准改变时回到 Spec；API、数据模型、安全边界或核心技术取舍改变时回到 Design；任务拆分、依赖或回滚方案失效时回到 Plan。Agent 不能把实质变化藏进实现阶段。

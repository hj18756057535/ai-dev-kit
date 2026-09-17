# AI Dev Kit

本地 AI 辅助开发工具包：让开发计划可见，让模型在授权范围内自主完成实现和自测，把关键结果交给人员 Review、验证和后续把控。

## 开发主线

**明确目标和范围 → 展示开发计划 → 实现与自测 → 人工 Review 和验证。**

- 只保留影响正确性、授权和交付质量的约束；搜索顺序、排查路径和局部实现由模型选择。
- 新任务默认 `plan-first`，不要求逐份批准 Spec、Design、Plan。关键歧义、重大取舍、超范围或有明确授权要求的操作才请求决定。
- 小改动可以直接完成并汇报；需要持续开发、跨仓协调或多人交接时建立任务目录。
- 旧任务缺少 `workflow` 字段时仍按 `staged` 处理，保留原审批顺序。升级工具不会自动迁移任务或覆盖项目规则。
- 自测通过与人工验收分开；指定人员负责最终 Review、验证、风险接受和发布决定。

## 计划与产物

默认新开发任务只生成五个文件：

| 文件 | 作用 |
|---|---|
| `PLAN.md` | 当前目标、范围、验收标准、切片、依赖、进展、阻塞和下一步 |
| `TEST-REPORT.md` | 当前代码范围、自测结果、未验证项和人工交接重点 |
| `ACCEPTANCE.md` | 实际人员的 Review、验证及决定 |
| `WORKFLOW.md` | 稳定阅读入口与续接提示 |
| `task.json` | 来源、框架组合、流程类型和人工决定记录 |

PLAN 的进度更新替换；运行历史独立放入 `evidence/`。复杂任务再展开 SPEC、DESIGN、技术画像或专项 REVIEW，由 PLAN 引用。模板保留供按需使用，不强制生成或填满。

老项目路线额外生成基线、知识清单与转化说明，只在独立副本提炼知识，人工确认后再创建新开发任务。

## 快速开始

正式业务工作区应锁定已发布版本的独立 checkout。以下以目标版本 0.5.0 为例；版本号更新不代表已经发布：

```powershell
$devKitPath = 'D:/ai-develop/ai-dev-kit-releases/0.5.0'
pwsh "$devKitPath/scripts/New-DevWorkspace.ps1" -WorkspacePath .
pwsh "$devKitPath/scripts/Test-DevWorkspace.ps1" -WorkspacePath .
pwsh "$devKitPath/scripts/Start-DevTask.ps1" `
  -WorkspacePath . -TaskId PROJ-001 -Title "供应商管理" `
  -Track new-project -RequirementSource "requirements/PROJ-001.md"
```

初始化不会 clone 或改写业务仓库。填写生成的本机规则模板和 `.devkit/devkit.config.json` 中的实际仓库、工具及质量门。完整步骤见 [接入指南](docs/adoption.md)。

查看实际计划：

```powershell
pwsh "$devKitPath/scripts/Get-DevTaskStatus.ps1" -WorkspacePath . -TaskId PROJ-001
```

继续任务可以直接说：

> 恢复 PROJ-001，核对范围、授权、计划和代码状态，展示当前切片及下一步。在已授权范围内完成工作并自测；仅关键决定或超范围操作请求我判断。更新计划和证据，交接人工 Review 重点。

需要传统顺序审批的任务，在创建时显式传 `-Workflow staged`。老项目转化使用 `-Track legacy-modernization`。

## 校验与人工交接

```powershell
pwsh "$devKitPath/scripts/Invoke-DevQualityGates.ps1" -WorkspacePath . -TaskId PROJ-001
pwsh "$devKitPath/scripts/Test-DevTask.ps1" -TaskPath ./.agent-work/PROJ-001 -ReadyFor verification
```

质量门按可执行文件和参数数组运行，每次保存 JSON、Markdown 报告及日志，不覆盖 TEST-REPORT 的人工摘要。必需检查失败返回失败；未启用、可选失败和人工待验证项须在交接中说明。

`Test-DevTask` 对 plan-first 只检查必要文件及人工决定记录，不认证内容完成。状态命令直接展示 PLAN，不根据最近的 passed 推断开发阶段。当前报告尚无代码指纹有效性检查，Reviewer 必须核对测试对应范围和测试后改动。

人工完成 Review、验证后，可记录明确决定：

```powershell
pwsh "$devKitPath/scripts/Set-DevTaskApproval.ps1" `
  -TaskPath ./.agent-work/PROJ-001 -Gate acceptance `
  -Status approved -ApprovedBy "开发者" `
  -Notes "填写实际切片、代码版本、验收证据及已接受风险"
```

Agent 不代填通过；ApprovedBy 是记录字段，不是身份认证。历史批准也不证明后来修改的代码已经验收。

## 按需使用 Skill

| 能力 | Skill |
|---|---|
| 范围和验收标准 | `$analyze-cross-repo-requirement` |
| 持续功能开发 | `$deliver-new-project` |
| 老项目知识与转化 | `$modernize-legacy-project` |
| 专项 Review 与证据核对 | `$review-and-verify-change` |
| API 设计 / OpenAPI 消费 | `$design-api-contract` / `$consume-openapi-contract` |
| 数据库 / 数据访问优化 | `$evolve-database-schema` / `$optimize-data-access` |
| Java 后端 / Vue 前端 | `$develop-java-spring-mybatis` / `$develop-vue-typescript-frontend` |
| Figma / 国际化 | `$implement-ui-from-figma` / `$manage-frontend-i18n` |

项目 Profile 和仓库规则决定技术标准、依赖策略及验证责任。例如浏览器验证可以由人工负责，不能将某个项目偏好变成全局禁令。

## 维护与接入

`.agents/skills` 是跨工具规范源；`.codex/agents` 和 `.claude` 提供工具适配。工作区通过链接发现 Core、一个 Profile 和可选 Extensions，使用锁文件固定版本与内容。

- [新开发工作流](docs/workflows/new-project.md)
- [老项目转化](docs/workflows/legacy-modernization.md)
- [架构和职责](docs/architecture.md)
- [版本与 Pack](docs/versioning-and-packs.md)
- [方法取舍](docs/methodology.md)
- [交付约定](policies/delivery-policy.md)、[关键结果校验](policies/quality-gates.md)

修改框架运行 `pwsh ./scripts/Test-DevKit.ps1`；修改任务脚本还运行 `pwsh ./tests/smoke.ps1`。本地修改、提交、发布和升级业务工作区是不同操作，按实际授权执行。

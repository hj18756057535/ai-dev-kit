---
name: deliver-new-project
description: 通过明确的规格、设计、实施计划、验证和人工验收门交付全新应用、服务、模块或边界清晰的新能力。用于完成需求接入后的新项目或新模块开发，可跨后端和前端仓库。保持现有行为的老项目重构应使用 modernize-legacy-project。
---

# 新项目交付

把任务目录作为持久状态。每次继续任务时先读 `WORKFLOW.md` 和 `task.json`，再读取当前阶段所需产物。运行 `Get-DevTaskStatus.ps1` 可以查看当前阶段和下一步。

## 阶段 1：确认 Spec 门

要求 `approvals.spec.status` 等于 `approved`。规格缺失、过期或需求版本变化时，使用 `$analyze-cross-repo-requirement` 更新规格并停止等待开发者审阅。

## 阶段 2：技术设计

1. 在 `DESIGN.md` 定义系统边界、所有权、数据流和控制流、API/事件、失败行为、安全、可观测性、发布和回滚。
2. 根据仓库和本机环境事实填写 `TECHNICAL-PROFILE.md`，记录语言/框架、持久化与迁移方式、契约来源、构建/测试命令和适用 Skill；不得凭空选择技术栈。
3. 服务、前后端、RPC、事件或外部消费者边界使用 `$design-api-contract`；消费既有 Swagger/OpenAPI 契约使用 `$consume-openapi-contract`；初始 Schema 或持久化模型变化使用 `$evolve-database-schema`。
4. Figma 是界面设计来源时使用 `$implement-ui-from-figma` 提取节点、组件、令牌、资源和状态映射，不根据单张截图猜完整交互。
5. 优先遵循项目既有约定；新增生产依赖必须得到开发者明确批准。
6. 只记录真正影响决策的备选方案和取舍，不为形式制造文档。
7. 完成后停在 Design 审批门，不得自行批准。

## 阶段 3：实施计划

1. 要求 design 已批准。
2. 按产生可测试结果的端到端纵向切片拆分工作，不按“全部数据库、全部后端、全部前端”粗分。
3. `PLAN.md` 和 `TASKS.md` 的每项任务都写明仓库、具体区域、预期改动、验证、依赖、负责人和回滚。
4. 先扩展兼容契约，再迁移消费者；只有采用证据充分后才清理旧路径。
5. 完成后停在 Plan 审批门。

## 阶段 4：纵向切片开发

1. 要求 spec、design 和 plan 都已批准。
2. 默认保留一个主要实现写入者。只有用户要求并行协作时才委派只读盘点、测试分析或 Review；并行写入只能分配到互不重叠的仓库或隔离 worktree。
3. 实现最小的未完成切片。Java/Spring/MyBatis 后端使用 `$develop-java-spring-mybatis`；Vue 3 + TypeScript 前端使用 `$develop-vue-typescript-frontend`；Figma 还原和 OpenAPI 调用方集成分别叠加 `$implement-ui-from-figma`、`$consume-openapi-contract`；其他技术栈按 `TECHNICAL-PROFILE.md` 选择规则。
4. 涉及集合加载、分页、Join、批量访问或性能敏感查询时使用 `$optimize-data-access`；涉及用户文案、locale 资源或本地化交互时使用 `$manage-frontend-i18n`。
5. 随行为变化补测试，立即运行定向验证、检查 diff，并更新 `TASKS.md`、`CHANGES.md` 和 `DECISIONS.md`。
6. 只在已批准设计仍成立时继续下一片；范围、契约、数据设计、安全边界或关键假设改变时回到相应审批门。

## 阶段 5：Review、验证与验收

1. 使用 `$review-and-verify-change`，明确各仓库 base/head 版本。
2. 先报告 Findings，再由主要写入者修复已确认问题，并重新运行定向测试和 Review。
3. 要求已启用质量门通过；例外必须记录开发者明确的风险决定。
4. 向开发者提供 `REVIEW.md`、`TEST-REPORT.md`、回滚说明和已知限制，用于亲自调试和验收。
5. 未经明确授权，不提交、不合并、不部署，也不记录人工验收通过。

当计划主要按技术层拆分或任务过大时，读取 [references/vertical-slices.md](references/vertical-slices.md)。


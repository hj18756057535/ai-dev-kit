---
name: review-and-verify-change
description: 独立审查和验证一个或多个仓库中的任务改动，优先发现真实的正确性与安全问题，运行已配置质量门，并为开发者验收生成可复现证据。用于实现切片完成后、人工验收前、修复后复查，或审计任务是否真正完成。测试命令通过不能替代代码 Review。
---

# 独立 Review 与验证

审查实际 diff 和运行证据，不只看实现者总结。把 Review 和修复分开：先报告 Findings，再由主要写入者修复已确认问题。

## 明确范围

1. 读取 `task.json`、已批准的 `SPEC.md`、`DESIGN.md`、`PLAN.md`、`CHANGES.md` 和仓库规则。
2. 记录各仓库准确的 base/head 版本、dirty 状态、生成文件、Schema/配置/依赖变化和未跟踪文件。
3. diff 范围不明确时停止；区分任务改动和原有未提交改动。

## Review

1. 追踪受影响的执行路径和契约。
2. 优先检查正确性、安全/隐私、授权、数据完整性、并发、失败恢复、兼容、运维安全和缺失测试。
3. 老项目对照 `LEGACY-BASELINE.md`、`CHARACTERIZATION.md` 和 `SPEC.md` 中的保留行为。
4. 服务或消费者契约变化使用 `$design-api-contract`，Schema/迁移使用 `$evolve-database-schema`，适用的 Java 后端使用 `$develop-java-spring-mybatis`，查询或批量路径使用 `$optimize-data-access`；项目专属 Skill 作为额外覆盖层。
5. 用户要求并行 Review 时，才把独立检查通道委派给只读 Reviewer，并等待全部结果；不要重复同一泛化 Review 提示。
6. 在 `REVIEW.md` 中写可行动 Finding：严重级别、精确位置、触发输入/状态、用户或系统影响、证据/复现、最小修复方向、必补测试和状态。纯风格问题除非掩盖实质风险，否则不报告。

统一使用以下严重级别：

- `Blocker`：凭证泄露、跨范围越权、不可逆数据丢失、可远程利用，或系统无法交付。
- `High`：可复现核心路径失败、业务结果错误、状态/事务破坏或严重兼容回归。
- `Medium`：有可信失败路径的边界、性能、韧性或测试缺口。
- `Low`：局部可维护性或低影响问题，通常不阻塞验收。

不要因为实现不符合个人偏好就提高级别。未证实的疑点放入残余风险，并说明缺少什么证据。

大型 Review 需要拆分检查通道时读取 [references/review-lanes.md](references/review-lanes.md)。

## 验证

1. 先根据验收标准和变更路径设计定向测试，再运行大范围测试套件。
2. 使用 Dev Kit 的 `scripts/Invoke-DevQualityGates.ps1` 运行已启用质量门；检查退出码和日志，不从不完整输出声称通过。
3. 在 `TEST-REPORT.md` 记录环境、命令、版本、结果、证据路径、跳过项、不稳定性和验收标准覆盖。
4. 按风险验证回滚或降级机制；老项目还要比较新旧行为和非功能阈值。
5. 修复后重新运行相关检查；旧证据不能证明当前版本完成。

## 完成判断

把 Review 结论标为：`ready-for-human-acceptance`、`changes-required` 或 `blocked-by-missing-evidence`。不得记录人工验收批准；向开发者提供残余风险和精确的人工验证步骤。


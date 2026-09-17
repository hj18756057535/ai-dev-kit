---
name: modernize-legacy-project
description: 从老项目独立副本提炼业务、契约、数据和工程知识，形成目标新框架的转化交接包。用于重构评估和新项目输入准备，默认不大规模改写生产代码。
---

# 老项目知识提炼与转化

先核对独立副本、源仓库/commit、当前工作区和允许实验的范围。以 PLAN.md 展示分析切片、进展和下一步；plan-first 在已授权范围内推进，staged 或 workflow 缺失的任务保留原 Spec、Design、Plan 审批。

## 必要产物

- LEGACY-BASELINE.md：环境、构建/运行命令、代表路径、已知失败和证据。无法复现时说明缺口，不能伪造成功基线。
- LEGACY-KNOWLEDGE.md：领域规则、不变量、权限、API、数据语义、任务和运维知识；重要结论链接代码、测试、Schema 或运行证据。
- TRANSFORMATION-BRIEF.md：老资产的保留、封装、重写、替换或淘汰建议，以及目标模块、预期行为和验证方式。只携带新开发需要的资产，不复制整个旧框架成为永久依赖。

按影响深入分析，必要时用小型探针或 PoC 验证关键假设；PoC 不算生产实现。区分需要继承的行为、明确变更和历史偶然行为。复杂目标规格/设计按需拆分，避免重复记录。

## 交接

TEST-REPORT.md 记录证据缺口、可信度、残余风险和人工 Review 重点。开发者确认交接包后，创建独立 new-project 任务，以 TRANSFORMATION-BRIEF.md 为来源，后续编码使用 $deliver-new-project。

划分资产时读取 [references/legacy-safety-patterns.md](references/legacy-safety-patterns.md)。关键授权见 [交付约定](../../../policies/delivery-policy.md)。


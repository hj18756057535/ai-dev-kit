# 老项目知识提炼与转化

在独立副本确认来源 commit、允许分析/实验的范围，再通过 PLAN.md 展示计划与进展。原项目和生产环境保持不变。

需要沉淀：

- LEGACY-BASELINE.md：构建、运行路径、环境、既有失败与复现证据。
- LEGACY-KNOWLEDGE.md：领域规则、权限、契约、数据语义、调度和运维知识。
- TRANSFORMATION-BRIEF.md：保留、封装、重写、替换或淘汰建议，目标模块及验证方法。
- TEST-REPORT.md：证据可信度、未验证部分和人工检查重点。

只转交有明确价值的规则、算法、样例、契约和测试资产。旧目录、基础类、框架版本及历史兼容代码不自动进入新系统。允许范围内的 PoC 用于验证关键假设，不冒充生产交付。

plan-first 在授权范围内连续推进，必要规格和设计按需展开；staged/无 workflow 的任务保留原 Spec、Design、Plan 审批。人工确认交接包后，创建独立 new-project 任务，以 TRANSFORMATION-BRIEF.md 为来源，进入统一开发流程。

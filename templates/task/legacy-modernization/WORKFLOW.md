# {{TASK_ID}} 老项目知识提炼与框架转化导航

> 任务：{{TASK_TITLE}}  
> 需求来源：`{{REQUIREMENT_SOURCE}}`  
> 只在单独拉取的老项目副本中工作；本路线负责形成新项目输入包，不维护第二套完整开发生命周期。权威审批状态以 `task.json` 为准。

## 完整流程

```text
1. 确认独立副本并复现现状基线
   ↓
2. 提炼业务、接口、数据、运维和代码知识 ──────→ 人工审批 Spec
   ↓
3. 给出重构建议并映射到目标新框架 ────────────→ 人工审批 Design
   ↓
4. 形成转化说明和面向新系统的纵向切片 ────────→ 人工审批 Plan
   ↓
5. 补齐契约、Schema 说明、测试夹具和参考资产
   ↓
6. 独立 Review 知识证据、目标映射和 PoC
   ↓
7. 开发者确认交接包，新建 new-project 任务进入主流程
```

## 阶段表

| 阶段 | 必须产物 | 人工动作 | 退出条件 |
|---|---|---|---|
| 1. 独立基线 | `LEGACY-BASELINE.md`、`DISCOVERY.md` | 确认副本和来源版本 | 构建、运行、失败和依赖有证据 |
| 2. 知识/规格 | `LEGACY-KNOWLEDGE.md`、`SPEC.md` | 批准 `spec` | 继承规则、明确变化和未知项分开 |
| 3. 建议/目标设计 | `DESIGN.md`、`TRANSFORMATION-BRIEF.md` | 批准 `design` | 每项资产有处置建议和目标映射 |
| 4. 转化计划 | `PLAN.md`、`TASKS.md` | 批准 `plan` | 新系统纵向切片可追溯到老资产 |
| 5. 交接资产 | 契约、Schema 说明、样例、测试夹具、参考代码 | 决定哪些资产进入新项目 | 不复制整个老仓库或历史框架包袱 |
| 6. 独立审查 | `REVIEW.md`、`TEST-REPORT.md`、`evidence/` | 决定证据是否足够 | 重要结论、映射和 PoC 可复现 |
| 7. 交接验收 | `ACCEPTANCE.md` | 批准 `acceptance`，创建新项目任务 | 后续开发切换到 `$deliver-new-project` |

## 启动提示

```text
使用 $modernize-legacy-project 执行 {{TASK_ID}}。
确认这是老项目的独立副本；先完成 LEGACY-BASELINE.md 和 LEGACY-KNOWLEDGE.md，不要大规模改写代码。
随后使用 $analyze-cross-repo-requirement 明确应继承的能力和批准变化，停在 spec 审批门。
```

## 随时查看当前阶段

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Get-DevTaskStatus.ps1" `
  -WorkspacePath . `
  -TaskId {{TASK_ID}}
```

## 交接到新项目

开发者批准交接包后，创建一个独立任务；后续编码只走新项目主流程：

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Start-DevTask.ps1" `
  -WorkspacePath . `
  -TaskId <NEW-TASK-ID> `
  -Title "<新系统或新模块名称>" `
  -Track new-project `
  -RequirementSource ".agent-work/{{TASK_ID}}/TRANSFORMATION-BRIEF.md"
```

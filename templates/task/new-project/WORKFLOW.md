# {{TASK_ID}} 新项目开发流程导航

> 任务：{{TASK_TITLE}}  
> 需求来源：`{{REQUIREMENT_SOURCE}}`  
> 本文件说明完整路线；权威审批状态以 `task.json` 为准。

## 一张图看完整流程

```text
需求仓库
   ↓
1. 需求接入与仓库盘点
   ↓
2. 可测试规格 ──→ 人工审批 Spec
   ↓
3. 技术设计 ─────→ 人工审批 Design
   ↓
4. 纵向切片计划 ─→ 人工审批 Plan
   ↓
5. 分片开发、定向测试、更新证据
   ↓
6. 独立 Review、修复、质量门
   ↓
7. 开发者调试、产品验收、决定合并
```

## 阶段说明

| 阶段 | Agent 主要工作 | 必须产物 | 人工动作 | 退出条件 |
|---|---|---|---|---|
| 1. 需求接入 | 读取需求 Git、记录版本、盘点前后端和运行依赖 | `REQUIREMENT.md`、`DISCOVERY.md` | 回答阻塞问题 | 来源和影响范围可追溯 |
| 2. 可测试规格 | 把需求写成场景、边界、错误和验收标准 | `SPEC.md` | 审阅并批准 `spec` | 每条标准都有验证方法 |
| 3. 技术设计 | 明确架构、API、数据、安全、观测、发布和回滚 | `DESIGN.md`、`TECHNICAL-PROFILE.md` | 审阅并批准 `design` | 技术取舍和风险明确 |
| 4. 实施计划 | 按端到端纵向切片拆任务，不按前后端大层拆分 | `PLAN.md`、`TASKS.md`、`DECISIONS.md` | 审阅并批准 `plan` | 每片可独立开发、测试、Review、回滚 |
| 5. 开发 | 一个主写入者逐片实现并运行定向测试 | Git diff、`CHANGES.md`、更新后的 `TASKS.md` | 调试关键路径 | 当前切片达到验收标准 |
| 6. Review/验证 | 独立读 diff、追调用链、运行质量门并修复 | `REVIEW.md`、`TEST-REPORT.md`、`evidence/` | 决定残余风险是否可接受 | 必选质量门通过或有明确风险决定 |
| 7. 人工验收 | 开发者复现、调试、业务验收并检查回滚 | `ACCEPTANCE.md` | 批准 `acceptance`，决定提交/合并/发布 | 人工验收完成 |

## 每阶段怎么启动

### 1～2：需求和规格

```text
使用 $analyze-cross-repo-requirement 分析 {{TASK_ID}}。
完成 REQUIREMENT.md、DISCOVERY.md 和 SPEC.md 后停止，不要开始设计或编码。
```

开发者确认后记录审批：

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Set-DevTaskApproval.ps1" `
  -TaskPath ./.agent-work/{{TASK_ID}} `
  -Gate spec -Status approved -ApprovedBy "<开发者>"
```

### 3：技术设计

```text
使用 $deliver-new-project 继续 {{TASK_ID}}。
只完成 DESIGN.md 和 TECHNICAL-PROFILE.md；按需使用 API 设计、OpenAPI 消费、数据库、后端、前端、Figma 和国际化 Skill，然后停止等待 design 审批。
```

### 4：实施计划

```text
继续使用 $deliver-new-project，把 {{TASK_ID}} 拆成可独立验证和回滚的纵向切片。
完成 PLAN.md、TASKS.md、DECISIONS.md 后停止等待 plan 审批。
```

### 5：逐片开发

```text
继续使用 $deliver-new-project，实现 {{TASK_ID}} 中最小的未完成纵向切片。
修改代码、补测试、运行定向验证并更新 TASKS.md 与 CHANGES.md；方案发生实质变化时回到审批门。
```

### 6：独立 Review 和质量门

```text
使用 $review-and-verify-change 审查 {{TASK_ID}} 的实际 Git diff 和测试证据。
先输出 Findings，再由主开发 Agent 修复已确认问题，最后重新验证。
```

### 7：人工验收

开发者阅读 `REVIEW.md`、`TEST-REPORT.md`、`ACCEPTANCE.md`，亲自完成关键场景调试。Agent 不得代替开发者记录验收通过，也不得未经授权提交、合并或部署。

## 随时查看当前阶段

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Get-DevTaskStatus.ps1" `
  -WorkspacePath . `
  -TaskId {{TASK_ID}}
```

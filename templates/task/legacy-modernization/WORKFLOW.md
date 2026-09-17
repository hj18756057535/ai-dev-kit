# {{TASK_ID}} 老项目转化入口

任务：{{TASK_TITLE}}；需求：{{REQUIREMENT_SOURCE}}。

先读 task.json 和 PLAN.md。只在老项目独立副本中建立基线、提炼知识、映射目标框架并形成交接包；不在评估中大规模重写生产代码。

- LEGACY-BASELINE.md：来源版本、可复现路径和现有失败。
- LEGACY-KNOWLEDGE.md：需要继承的规则、契约、数据语义和证据。
- TRANSFORMATION-BRIEF.md：资产处置、目标模块与新开发切片。
- PLAN.md：当前安排、进展、下一步和待决定项。
- TEST-REPORT.md：当前证据缺口及人工 Review 重点。

plan-first 按授权自主分析；staged 或缺少 workflow 字段的旧任务仍保留 Spec、Design、Plan 顺序审批。

人工确认交接包后，创建独立 new-project 任务，以 TRANSFORMATION-BRIEF.md 为需求来源，后续开发使用 $deliver-new-project。

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Get-DevTaskStatus.ps1" -WorkspacePath . -TaskId {{TASK_ID}}
```

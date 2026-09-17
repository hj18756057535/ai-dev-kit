# {{TASK_ID}} 开发入口

任务：{{TASK_TITLE}}；需求：{{REQUIREMENT_SOURCE}}。

先读 task.json 确认 workflow，再读 PLAN.md。plan-first 的主线：明确范围和验收 → 展示计划 → 在授权内实现与自测 → 交给人工 Review、验证和后续把控。

- PLAN.md 维护当前计划与进度；TEST-REPORT.md 维护当前自测与交接。
- 规格、设计、技术画像、决策日志等只按实际需要展开。
- staged 或缺少 workflow 字段的旧任务保留 Spec、Design、Plan 顺序审批；不得自动迁移。
- 发布、破坏性操作、关键业务歧义或超出授权的实质变化交由开发者决定。

继续任务：

> 恢复当前任务，核对范围、授权、计划和代码状态，展示当前切片及下一步。在已授权范围内完成工作并自测；仅关键决定或超范围操作请求我判断。更新 PLAN.md 和 TEST-REPORT.md，交接人工 Review 重点。

查看计划：

```powershell
pwsh "{{DEVKIT_COMMAND_PATH}}/scripts/Get-DevTaskStatus.ps1" -WorkspacePath . -TaskId {{TASK_ID}}
```

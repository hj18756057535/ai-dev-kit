[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [Parameter(Mandatory)][string]$TaskId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

Assert-DevKitTaskId $TaskId
$workspace = Assert-SafeWorkspacePath $WorkspacePath
$taskPath = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace ".agent-work/$TaskId")
$task = Get-DevKitTaskManifest $taskPath
$workflow = Get-DevKitTaskWorkflow $task

Write-Host "任务：$($task.taskId) — $($task.title)"
Write-Host "路线：$($task.track)；流程：$workflow"
Write-Host "任务目录：$taskPath"
Write-Host '当前计划（由任务负责人维护；文件存在不代表内容已完成）：'
$planPath = Join-Path $taskPath 'PLAN.md'
if (Test-Path -LiteralPath $planPath -PathType Leaf) {
    Write-Host (Get-Content -LiteralPath $planPath -Raw -Encoding utf8)
}
else {
    Write-Warning 'PLAN.md 缺失，请先明确目标、范围、验收与下一步。'
}

if ($workflow -eq 'staged') {
    foreach ($gate in @('spec', 'design', 'plan')) {
        $property = $task.approvals.PSObject.Properties[$gate]
        $status = if ($null -eq $property) { 'missing' } else { [string]$property.Value.status }
        Write-Host "旧流程决定记录：$gate=$status"
    }
    Write-Host 'staged 保留 Spec → Design → Plan 顺序审批；不得自行迁移或绕过。'
}
$acceptance = $task.approvals.PSObject.Properties['acceptance']
if ($null -ne $acceptance) {
    Write-Host "人工验收记录：$($acceptance.Value.status)；人员=$($acceptance.Value.by)；时间=$($acceptance.Value.at)"
    Write-Host "决定范围/说明：$($acceptance.Value.notes)"
}
Write-Host '下一步：以 PLAN.md 的当前切片、阻塞和已有授权为准；实现并自测后更新 TEST-REPORT.md，交给人工 Review 和验证。'
Write-Host '历史记录不证明当前代码完成。此命令不根据审批时间或最近的 passed 推断进度。'
Write-Host "当前交接：$taskPath/TEST-REPORT.md"
Write-Host "历史质量门证据：$taskPath/evidence/quality-gates"
if ([string]$task.track -eq 'legacy-modernization') {
    Write-Host '人工确认转化交接包后，创建独立的 new-project 任务，以 TRANSFORMATION-BRIEF.md 为来源。'
}

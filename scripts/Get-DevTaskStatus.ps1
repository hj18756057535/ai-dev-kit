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
$qualitySummary = Get-LatestDevKitQualitySummary $taskPath

function Get-ApprovalStatus {
    param([Parameter(Mandatory)][string]$Name)

    $property = $task.approvals.PSObject.Properties[$Name]
    if ($null -eq $property) { return 'missing' }
    return [string]$property.Value.status
}

$specStatus = Get-ApprovalStatus 'spec'
$designStatus = Get-ApprovalStatus 'design'
$planStatus = Get-ApprovalStatus 'plan'
$acceptanceStatus = Get-ApprovalStatus 'acceptance'
$qualityStatus = if ($null -eq $qualitySummary) { '尚未运行' } else { [string]$qualitySummary.overallStatus }
$devKitPath = ([string](Get-DevKitConfig $workspace).devKitPath).Replace('\', '/')
$devKitCommandPath = if ([System.IO.Path]::IsPathRooted($devKitPath) -or $devKitPath.StartsWith('.')) {
    $devKitPath
}
else {
    './' + $devKitPath
}
$taskRelativePath = ".agent-work/$TaskId"
$isLegacy = [string]$task.track -eq 'legacy-modernization'

if ($acceptanceStatus -eq 'approved') {
    $currentStage = 8
    if ($isLegacy) {
        $stageName = '转化交接包已批准'
        $nextAction = "创建独立的 new-project 任务，把 $taskRelativePath/TRANSFORMATION-BRIEF.md 作为需求来源；后续开发使用 `$deliver-new-project。"
    }
    else {
        $stageName = '已完成人工验收'
        $nextAction = '任务已通过人工验收。提交、合并和部署仍需开发者单独决定。'
    }
}
elseif ($specStatus -ne 'approved') {
    $currentStage = 1
    if ($isLegacy) {
        $stageName = '独立基线、知识提炼与规格确认'
        $nextAction = "确认工作目录是老项目独立副本；使用 `$modernize-legacy-project 为 $TaskId 完成 LEGACY-BASELINE.md 和 LEGACY-KNOWLEDGE.md，再使用 `$analyze-cross-repo-requirement 完成 SPEC.md，最后由开发者审批 spec。"
    }
    else {
        $stageName = '需求分析与规格确认'
        $nextAction = "使用 `$analyze-cross-repo-requirement 分析 $TaskId，完成 REQUIREMENT.md、DISCOVERY.md 和 SPEC.md，然后由开发者审批 spec。"
    }
}
elseif ($designStatus -ne 'approved') {
    $currentStage = 3
    if ($isLegacy) {
        $stageName = '重构建议与目标框架设计'
        $nextAction = "使用 `$modernize-legacy-project 继续 $TaskId，完成 DESIGN.md 和 TRANSFORMATION-BRIEF.md，给出保留、适配、重写、替换和淘汰建议，等待开发者审批 design。"
    }
    else {
        $stageName = '技术设计'
        $nextAction = "使用 `$deliver-new-project 继续 $TaskId，仅完成 DESIGN.md 和 TECHNICAL-PROFILE.md，等待开发者审批 design。"
    }
}
elseif ($planStatus -ne 'approved') {
    $currentStage = 4
    $stageName = if ($isLegacy) { '新框架转化计划' } else { '实施计划' }
    $workflowSkill = if ($isLegacy) { '$modernize-legacy-project' } else { '$deliver-new-project' }
    $nextAction = "使用 $workflowSkill 继续 $TaskId，把方案拆成可验证、可回滚的纵向切片，完成 PLAN.md、TASKS.md 和 DECISIONS.md，等待开发者审批 plan。"
}
elseif ($null -eq $qualitySummary) {
    $currentStage = 5
    if ($isLegacy) {
        $stageName = '整理新项目交接资产'
        $nextAction = "使用 `$modernize-legacy-project 为 $TaskId 补齐契约、Schema 说明、测试夹具和参考资产；不要大规模改写老代码或复制整个老仓库。准备完成时调用 `$review-and-verify-change。"
    }
    else {
        $stageName = '纵向切片开发'
        $nextAction = "使用 `$deliver-new-project 实现 $TaskId 的最小待办切片；每个切片完成后更新 TASKS.md、CHANGES.md 并运行定向测试。准备完成时调用 `$review-and-verify-change。"
    }
}
elseif ([string]$qualitySummary.overallStatus -eq 'passed') {
    $currentStage = 7
    if ($isLegacy) {
        $stageName = '人工确认转化交接包'
        $nextAction = "开发者审阅 LEGACY-KNOWLEDGE.md、TRANSFORMATION-BRIEF.md、REVIEW.md 和 TEST-REPORT.md；确认足以启动新项目后，记录 acceptance。"
    }
    else {
        $stageName = '人工调试与验收'
        $nextAction = "开发者阅读 REVIEW.md、TEST-REPORT.md 和 ACCEPTANCE.md，完成调试与业务验收后，使用 Set-DevTaskApproval.ps1 记录 acceptance。"
    }
}
else {
    $currentStage = 6
    $stageName = if ($isLegacy) { '知识证据与目标映射 Review' } else { '独立 Review 与质量验证' }
    $nextAction = "使用 `$review-and-verify-change 检查 $TaskId，修复已确认问题并重新运行质量门。当前质量状态：$qualityStatus。"
}

$stages = if ($isLegacy) {
    @(
        @{ Number = 1; Name = '独立副本与现状基线' },
        @{ Number = 2; Name = '知识提炼与 Spec 审批' },
        @{ Number = 3; Name = '重构建议、目标设计与 Design 审批' },
        @{ Number = 4; Name = '转化计划与 Plan 审批' },
        @{ Number = 5; Name = '整理新项目交接资产' },
        @{ Number = 6; Name = '知识证据与目标映射 Review' },
        @{ Number = 7; Name = '人工确认交接并创建新项目任务' }
    )
}
else {
    @(
        @{ Number = 1; Name = '需求接入与仓库盘点' },
        @{ Number = 2; Name = '可测试规格与 Spec 审批' },
        @{ Number = 3; Name = '技术设计与 Design 审批' },
        @{ Number = 4; Name = '实施计划与 Plan 审批' },
        @{ Number = 5; Name = '纵向切片开发' },
        @{ Number = 6; Name = '独立 Review 与质量门' },
        @{ Number = 7; Name = '人工调试与验收' }
    )
}

Write-Host ''
Write-Host "任务：$($task.taskId) — $($task.title)"
Write-Host "路线：$($task.track)"
if ($null -ne $task.PSObject.Properties['deliveryFramework']) {
    $frameworkExtensions = @($task.deliveryFramework.extensions | ForEach-Object { "$($_.name)@$($_.version)" })
    $frameworkExtensionText = if ($frameworkExtensions.Count -eq 0) { '无' } else { [string]::Join('、', $frameworkExtensions) }
    Write-Host "框架组合：Core@$($task.deliveryFramework.version)；Profile=$($task.deliveryFramework.profile.name)@$($task.deliveryFramework.profile.version)；Extensions=$frameworkExtensionText"
}
Write-Host "任务目录：$taskPath"
Write-Host ''
Write-Host '阶段进度：'
foreach ($stage in $stages) {
    $marker = if ($currentStage -eq 8 -or $stage.Number -lt $currentStage) {
        '[已完成]'
    }
    elseif ($stage.Number -eq $currentStage -or ($currentStage -eq 1 -and $stage.Number -eq 2)) {
        '[当前]'
    }
    else {
        '[待开始]'
    }
    Write-Host ("  {0} 阶段 {1}：{2}" -f $marker, $stage.Number, $stage.Name)
}

Write-Host ''
Write-Host "当前阶段：$stageName"
Write-Host "审批状态：spec=$specStatus；design=$designStatus；plan=$planStatus；acceptance=$acceptanceStatus"
Write-Host "质量状态：$qualityStatus"
Write-Host ''
Write-Host '下一步：'
Write-Host "  $nextAction"
Write-Host ''
Write-Host '常用命令：'
Write-Host "  查看流程：Get-Content -Raw $taskRelativePath/WORKFLOW.md"
Write-Host "  再看状态：pwsh `"$devKitCommandPath/scripts/Get-DevTaskStatus.ps1`" -WorkspacePath . -TaskId $TaskId"

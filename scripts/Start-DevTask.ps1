[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [Parameter(Mandatory)][string]$TaskId,
    [Parameter(Mandatory)][string]$Title,
    [Parameter(Mandatory)][ValidateSet('new-project', 'legacy-modernization')][string]$Track,
    [Parameter(Mandatory)][string]$RequirementSource,
    [ValidateSet('plan-first', 'staged')][string]$Workflow = 'plan-first'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

Assert-DevKitTaskId $TaskId
$workspace = Assert-SafeWorkspacePath $WorkspacePath
$config = Get-DevKitConfig $workspace
$frameworkContext = Assert-DevKitWorkspaceLock -WorkspacePath $workspace -Config $config
$taskRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace ".agent-work/$TaskId")
if (Test-Path -LiteralPath $taskRoot) {
    throw "Task already exists and will not be overwritten: $taskRoot"
}

New-Item -ItemType Directory -Path $taskRoot -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $taskRoot 'evidence/quality-gates') -Force | Out-Null

$createdAt = [DateTimeOffset]::Now.ToString('o')
$configuredDevKitPath = ([string]$config.devKitPath).Replace('\', '/')
$devKitCommandPath = if ([System.IO.Path]::IsPathRooted($configuredDevKitPath) -or $configuredDevKitPath.StartsWith('.')) {
    $configuredDevKitPath
}
else {
    './' + $configuredDevKitPath
}
$tokens = @{
    TASK_ID = $TaskId
    TASK_TITLE = $Title
    TRACK = $Track
    REQUIREMENT_SOURCE = $RequirementSource
    CREATED_AT = $createdAt
    DEVKIT_PATH = $configuredDevKitPath
    DEVKIT_COMMAND_PATH = $devKitCommandPath
}

$devKitRoot = Get-DevKitRoot
$templateDirectories = @((Join-Path $devKitRoot 'templates/task/common'))
if ($Track -eq 'new-project') {
    $templateDirectories += (Join-Path $devKitRoot 'templates/task/new-project')
}
else {
    $templateDirectories += (Join-Path $devKitRoot 'templates/task/legacy-modernization')
}

foreach ($templateDirectory in $templateDirectories) {
    Get-ChildItem -LiteralPath $templateDirectory -File | ForEach-Object {
        if ($Workflow -eq 'plan-first' -and $_.Name -notin @('PLAN.md', 'TEST-REPORT.md', 'ACCEPTANCE.md', 'WORKFLOW.md', 'LEGACY-BASELINE.md', 'LEGACY-KNOWLEDGE.md', 'TRANSFORMATION-BRIEF.md')) { return }
        Expand-DevKitTemplate -TemplatePath $_.FullName -DestinationPath (Join-Path $taskRoot $_.Name) -Tokens $tokens
    }
}

$approval = {
    [ordered]@{ status = 'pending'; by = ''; at = ''; notes = '' }
}
$manifest = [ordered]@{
    schemaVersion = 1
    workflow = $Workflow
    taskId = $TaskId
    title = $Title
    track = $Track
    status = 'intake'
    requirement = [ordered]@{ source = $RequirementSource; revision = '' }
    deliveryFramework = [ordered]@{
        version = [string]$frameworkContext.Lock.framework.version
        profile = [ordered]@{
            name = [string]$frameworkContext.Lock.profile.name
            version = [string]$frameworkContext.Lock.profile.version
        }
        extensions = @($frameworkContext.Lock.extensions | ForEach-Object {
            [ordered]@{ name = [string]$_.name; version = [string]$_.version }
        })
        stateSha256 = [string]$frameworkContext.Lock.stateSha256
        lockFile = '.devkit/devkit.lock.json'
    }
    repositories = [ordered]@{
        requirements = [string]$config.repositories.requirements.path
        backend = [string]$config.repositories.backend.path
        frontend = [string]$config.repositories.frontend.path
    }
    approvals = [ordered]@{
        spec = & $approval
        design = & $approval
        plan = & $approval
        acceptance = & $approval
    }
    risk = [ordered]@{ level = 'unknown'; rollbackRequired = $true; notes = '' }
    createdAt = $createdAt
    updatedAt = $createdAt
}
if ($Workflow -eq 'plan-first') {
    $manifest.Remove('status')
    $manifest.Remove('risk')
    $manifest.approvals = [ordered]@{ acceptance = & $approval }
}
Write-DevKitJson -Path (Join-Path $taskRoot 'task.json') -Value $manifest

Write-Host "任务已创建：$taskRoot"
Write-Host "完整流程：$taskRoot\WORKFLOW.md"
if ($Track -eq 'new-project') {
    Write-Host "第一步：读取 PLAN.md，明确范围和验收、展示切片计划，再按任务 workflow 推进。"
}
else {
    Write-Host "第一步：确认这是老项目独立副本；使用 `$modernize-legacy-project 为 $TaskId 建立基线、提炼知识并准备新项目转化包。"
}
& (Join-Path $PSScriptRoot 'Get-DevTaskStatus.ps1') -WorkspacePath $workspace -TaskId $TaskId

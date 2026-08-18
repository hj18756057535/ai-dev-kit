[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$devKitRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
. (Join-Path $devKitRoot 'scripts/DevKit.Common.ps1')
$tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
$testWorkspace = Join-Path $tempRoot ("ai-dev-kit-smoke-" + [guid]::NewGuid().ToString('N'))

try {
    New-Item -ItemType Directory -Path $testWorkspace -Force | Out-Null
    foreach ($repository in @('requirements', 'backend', 'frontend')) {
        New-Item -ItemType Directory -Path (Join-Path $testWorkspace "$repository/.git") -Force | Out-Null
    }

    & (Join-Path $devKitRoot 'scripts/New-DevWorkspace.ps1') -WorkspacePath $testWorkspace

    Copy-Item -LiteralPath (Join-Path $testWorkspace 'AGENTS.local.example.md') -Destination (Join-Path $testWorkspace 'AGENTS.local.md')

    $configPath = Join-Path $testWorkspace '.devkit/devkit.config.json'
    $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    $config.qualityGates = @(
        [pscustomobject][ordered]@{
            name = 'framework-self-check'
            repository = 'backend'
            executable = (Get-Process -Id $PID).Path
            arguments = @('-NoProfile', '-File', (Join-Path $devKitRoot 'scripts/Test-DevKit.ps1'))
            enabled = $true
            required = $true
        }
    )

    $extensionPath = Join-Path $testWorkspace 'packs/customer-a'
    & (Join-Path $devKitRoot 'scripts/New-DevKitPack.ps1') `
        -PackPath $extensionPath `
        -Kind 'extension' `
        -Name 'customer-a' `
        -Version '1.0.0'
    $extensionSkillPath = Join-Path $extensionPath 'skills/customer-a-delivery'
    New-Item -ItemType Directory -Path $extensionSkillPath -Force | Out-Null
    Write-DevKitText -Path (Join-Path $extensionSkillPath 'SKILL.md') -Content @'
---
name: customer-a-delivery
description: 用于验证客户 Extension Skill 的安装、版本锁定和跨工具链接。
---

# 客户 A 交付验证

仅用于 AI Dev Kit 烟雾测试。
'@
    $config.framework.extensions = @(
        [pscustomobject][ordered]@{
            name = 'customer-a'
            version = '1.0.0'
            path = 'packs/customer-a'
        }
    )
    Write-DevKitJson -Path $configPath -Value $config

    $localSkillPath = Join-Path $testWorkspace '.agents/skills/workspace-local'
    New-Item -ItemType Directory -Path $localSkillPath -Force | Out-Null
    Write-DevKitText -Path (Join-Path $localSkillPath 'SKILL.md') -Content @'
---
name: workspace-local
description: 用于验证同步不会删除工作区自行维护的 Skill。
---

# 工作区本地 Skill

同步框架时必须保留。
'@

    & (Join-Path $devKitRoot 'scripts/Sync-DevKitAdapters.ps1') -WorkspacePath $testWorkspace

    & (Join-Path $devKitRoot 'scripts/Test-DevWorkspace.ps1') -WorkspacePath $testWorkspace

    foreach ($requiredWorkspaceFile in @('.devkit/devkit.lock.json', '.devkit/active-context.md')) {
        if (-not (Test-Path -LiteralPath (Join-Path $testWorkspace $requiredWorkspaceFile) -PathType Leaf)) {
            throw "Versioned workspace file missing: $requiredWorkspaceFile"
        }
    }
    $activeContext = Get-Content -LiteralPath (Join-Path $testWorkspace '.devkit/active-context.md') -Raw
    if ($activeContext -notmatch 'customer-a 1\.0\.0') {
        throw 'Active context does not include the configured customer Extension.'
    }

    $expectedSkills = @(
        'analyze-cross-repo-requirement',
        'consume-openapi-contract',
        'design-api-contract',
        'develop-java-spring-mybatis',
        'develop-vue-typescript-frontend',
        'deliver-new-project',
        'evolve-database-schema',
        'implement-ui-from-figma',
        'modernize-legacy-project',
        'manage-frontend-i18n',
        'optimize-data-access',
        'review-and-verify-change',
        'customer-a-delivery',
        'workspace-local'
    )
    foreach ($skillName in $expectedSkills) {
        $canonicalSkill = Join-Path $testWorkspace ".agents/skills/$skillName/SKILL.md"
        $claudeSkillDirectory = Join-Path $testWorkspace ".claude/skills/$skillName"
        $claudeSkill = Join-Path $claudeSkillDirectory 'SKILL.md'
        if (-not (Test-Path -LiteralPath $canonicalSkill -PathType Leaf)) {
            throw "Smoke canonical skill missing: $skillName"
        }
        $claudeSkillItem = Get-Item -LiteralPath $claudeSkillDirectory -Force
        if (($claudeSkillItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            throw "Smoke Claude skill is not a link: $skillName"
        }
        if ((Get-FileHash -LiteralPath $canonicalSkill).Hash -ne (Get-FileHash -LiteralPath $claudeSkill).Hash) {
            throw "Smoke Claude skill does not match canonical content: $skillName"
        }
    }

    $nodeCommand = Get-Command 'node' -ErrorAction SilentlyContinue
    if ($null -ne $nodeCommand) {
        $openApiInspector = Join-Path $devKitRoot '.agents/skills/consume-openapi-contract/scripts/inspect-openapi.mjs'
        $swaggerFixture = Join-Path $devKitRoot 'tests/fixtures/openapi/swagger2.json'
        $openApiBefore = Join-Path $devKitRoot 'tests/fixtures/openapi/openapi32.json'
        $openApiAfter = Join-Path $devKitRoot 'tests/fixtures/openapi/openapi32-next.json'

        $swaggerSummaryText = (& $nodeCommand.Source $openApiInspector 'summary' '--input' $swaggerFixture 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) {
            throw "OpenAPI inspector Swagger smoke failed: $swaggerSummaryText"
        }
        $swaggerSummary = $swaggerSummaryText | ConvertFrom-Json
        if ([string]$swaggerSummary.specification.version -ne '2.0' -or [int]$swaggerSummary.operationCount -ne 1) {
            throw 'OpenAPI inspector did not recognize the Swagger 2.0 fixture.'
        }

        $openApiDiffText = (& $nodeCommand.Source $openApiInspector 'diff' '--before' $openApiBefore '--after' $openApiAfter 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) {
            throw "OpenAPI inspector diff smoke failed: $openApiDiffText"
        }
        $openApiDiff = $openApiDiffText | ConvertFrom-Json
        if ([string]$openApiDiff.after.specification.version -ne '3.2.0' -or
            [string]$openApiDiff.operations.added[0] -ne 'GET /pets/{id}') {
            throw 'OpenAPI inspector did not report the expected OpenAPI 3.2 operation addition.'
        }
    }
    else {
        Write-Warning 'Node.js is unavailable; skipping optional OpenAPI inspector execution smoke.'
    }

    & (Join-Path $devKitRoot 'scripts/Start-DevTask.ps1') `
        -WorkspacePath $testWorkspace `
        -TaskId 'NEW-001' `
        -Title 'Smoke new project' `
        -Track 'new-project' `
        -RequirementSource 'requirements/NEW-001.md'

    $newTask = Join-Path $testWorkspace '.agent-work/NEW-001'
    $newTaskManifest = Get-Content -LiteralPath (Join-Path $newTask 'task.json') -Raw | ConvertFrom-Json
    if ([string]$newTaskManifest.deliveryFramework.version -ne '0.3.0' -or
        [string]$newTaskManifest.deliveryFramework.profile.name -ne 'base' -or
        [string]$newTaskManifest.deliveryFramework.extensions[0].name -ne 'customer-a') {
        throw 'Task manifest does not record the locked framework, Profile, and Extension versions.'
    }
    $workflowPath = Join-Path $newTask 'WORKFLOW.md'
    $workflowContent = Get-Content -LiteralPath $workflowPath -Raw
    if ($workflowContent -match '\{\{[A-Z0-9_]+\}\}') {
        throw 'New-project WORKFLOW.md contains unresolved template tokens.'
    }
    $initialStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'NEW-001' 6>&1 | Out-String)
    if ($initialStatus -notmatch '当前阶段：需求分析与规格确认') {
        throw 'New-project initial status did not identify the requirement/specification stage.'
    }
    if ($initialStatus -match 'pwsh\s+"?\./[A-Za-z]:/') {
        throw 'New-project status generated an invalid relative prefix before an absolute cross-drive path.'
    }
    foreach ($gate in @('spec', 'design', 'plan')) {
        & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
            -TaskPath $newTask `
            -Gate $gate `
            -Status 'approved' `
            -ApprovedBy 'smoke-test'
    }
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $newTask -ReadyFor 'implementation'
    $implementationStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'NEW-001' 6>&1 | Out-String)
    if ($implementationStatus -notmatch '当前阶段：纵向切片开发') {
        throw 'New-project status did not advance to implementation after approvals.'
    }
    & (Join-Path $devKitRoot 'scripts/Invoke-DevQualityGates.ps1') -WorkspacePath $testWorkspace -TaskId 'NEW-001'
    & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
        -TaskPath $newTask `
        -Gate 'acceptance' `
        -Status 'approved' `
        -ApprovedBy 'smoke-test'
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $newTask -ReadyFor 'completion'
    $completedStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'NEW-001' 6>&1 | Out-String)
    if ($completedStatus -notmatch '当前阶段：已完成人工验收') {
        throw 'New-project status did not advance to completed after acceptance.'
    }

    & (Join-Path $devKitRoot 'scripts/Start-DevTask.ps1') `
        -WorkspacePath $testWorkspace `
        -TaskId 'LEGACY-001' `
        -Title 'Smoke legacy modernization' `
        -Track 'legacy-modernization' `
        -RequirementSource 'requirements/LEGACY-001.md'
    $legacyTask = Join-Path $testWorkspace '.agent-work/LEGACY-001'
    $legacyWorkflowContent = Get-Content -LiteralPath (Join-Path $legacyTask 'WORKFLOW.md') -Raw
    if ($legacyWorkflowContent -match '\{\{[A-Z0-9_]+\}\}') {
        throw 'Legacy WORKFLOW.md contains unresolved template tokens.'
    }
    $legacyStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyStatus -notmatch '当前阶段：独立基线、知识提炼与规格确认') {
        throw 'Legacy initial status did not identify the isolated baseline and knowledge-extraction stage.'
    }
    if ($legacyStatus -match 'pwsh\s+"?\./[A-Za-z]:/') {
        throw 'Legacy status generated an invalid relative prefix before an absolute cross-drive path.'
    }
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $legacyTask -ReadyFor 'spec-review'
    foreach ($artifact in @('LEGACY-BASELINE.md', 'LEGACY-KNOWLEDGE.md', 'TRANSFORMATION-BRIEF.md')) {
        if (-not (Test-Path -LiteralPath (Join-Path $legacyTask $artifact))) {
            throw "Legacy smoke artifact missing: $artifact"
        }
    }
    foreach ($obsoleteArtifact in @('CHARACTERIZATION.md', 'MIGRATION-PLAN.md')) {
        if (Test-Path -LiteralPath (Join-Path $legacyTask $obsoleteArtifact)) {
            throw "Legacy smoke task still contains obsolete in-place migration artifact: $obsoleteArtifact"
        }
    }
    foreach ($gate in @('spec', 'design', 'plan')) {
        & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
            -TaskPath $legacyTask `
            -Gate $gate `
            -Status 'approved' `
            -ApprovedBy 'smoke-test'
    }
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $legacyTask -ReadyFor 'implementation'
    $legacyHandoffStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyHandoffStatus -notmatch '当前阶段：整理新项目交接资产') {
        throw 'Legacy status did not advance to new-project handoff asset preparation.'
    }
    & (Join-Path $devKitRoot 'scripts/Invoke-DevQualityGates.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001'
    $legacyAcceptanceStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyAcceptanceStatus -notmatch '当前阶段：人工确认转化交接包') {
        throw 'Legacy status did not advance to transformation-package acceptance.'
    }
    & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
        -TaskPath $legacyTask `
        -Gate 'acceptance' `
        -Status 'approved' `
        -ApprovedBy 'smoke-test'
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $legacyTask -ReadyFor 'completion'
    $legacyCompletedStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyCompletedStatus -notmatch '当前阶段：转化交接包已批准' -or $legacyCompletedStatus -notmatch '创建独立的 new-project 任务') {
        throw 'Legacy completion did not hand off to the new-project workflow.'
    }

    Write-DevKitText -Path (Join-Path $extensionPath 'rules.md') -Content "# customer-a Extension`n`n同版本内容变更锁定测试。`n"
    $workspaceRejectedDrift = $false
    try {
        & (Join-Path $devKitRoot 'scripts/Test-DevWorkspace.ps1') -WorkspacePath $testWorkspace
    }
    catch {
        $workspaceRejectedDrift = $true
    }
    if (-not $workspaceRejectedDrift) {
        throw 'Workspace validation did not reject same-version Extension content drift.'
    }
    $syncRejectedDrift = $false
    try {
        & (Join-Path $devKitRoot 'scripts/Sync-DevKitAdapters.ps1') -WorkspacePath $testWorkspace
    }
    catch {
        $syncRejectedDrift = $true
    }
    if (-not $syncRejectedDrift) {
        throw 'Synchronization did not require explicit acceptance for same-version source changes.'
    }
    & (Join-Path $devKitRoot 'scripts/Sync-DevKitAdapters.ps1') -WorkspacePath $testWorkspace -AcceptSourceChanges
    & (Join-Path $devKitRoot 'scripts/Test-DevWorkspace.ps1') -WorkspacePath $testWorkspace
    if (-not (Test-Path -LiteralPath (Join-Path $testWorkspace '.agents/skills/workspace-local/SKILL.md') -PathType Leaf)) {
        throw 'Framework re-synchronization removed the workspace-local Skill.'
    }

    Write-Host 'Smoke tests passed.'
}
finally {
    $resolvedWorkspace = [System.IO.Path]::GetFullPath($testWorkspace)
    $tempPrefix = $tempRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if ($resolvedWorkspace.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase) -and $resolvedWorkspace -ne $tempRoot -and (Test-Path -LiteralPath $resolvedWorkspace)) {
        Remove-Item -LiteralPath $resolvedWorkspace -Recurse -Force
    }
}

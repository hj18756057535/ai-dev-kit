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

    $backendSkillPath = Join-Path $testWorkspace 'backend/.agents/skills/backend-domain'
    New-Item -ItemType Directory -Path $backendSkillPath -Force | Out-Null
    Write-DevKitText -Path (Join-Path $backendSkillPath 'SKILL.md') -Content @"
---
name: backend-domain
description: 用于验证后端子仓库 Skill 会以链接汇聚到工作区根目录。
---

# 后端领域 Skill

只在后端仓库范围内使用。
"@
    $frontendClaudeSkillPath = Join-Path $testWorkspace 'frontend/.claude/skills/frontend-legacy-ui'
    New-Item -ItemType Directory -Path $frontendClaudeSkillPath -Force | Out-Null
    Write-DevKitText -Path (Join-Path $frontendClaudeSkillPath 'SKILL.md') -Content @"
---
name: frontend-legacy-ui
description: 用于验证 Claude 专属子仓库 Skill 的根目录发现链接。
---

# 前端 Claude Skill

只在前端仓库范围内使用。
"@
    $backendCodexAgents = Join-Path $testWorkspace 'backend/.codex/agents'
    New-Item -ItemType Directory -Path $backendCodexAgents -Force | Out-Null
    Write-DevKitText -Path (Join-Path $backendCodexAgents 'backend-domain.toml') -Content @"
name = "backend_domain"
description = "验证后端子仓库 Codex Agent 的工作区汇聚。"
developer_instructions = """
只读分析后端领域边界并返回证据。
"""
"@
    $frontendClaudeAgents = Join-Path $testWorkspace 'frontend/.claude/agents'
    New-Item -ItemType Directory -Path $frontendClaudeAgents -Force | Out-Null
    Write-DevKitText -Path (Join-Path $frontendClaudeAgents 'frontend-ui.md') -Content @"
---
name: frontend-ui
description: 验证前端子仓库 Claude Agent 的工作区汇聚。
---

只读分析前端 UI 边界并返回证据。
"@

    & (Join-Path $devKitRoot 'scripts/New-DevWorkspace.ps1') -WorkspacePath $testWorkspace

    # 模拟 0.3.x 工作区已有未登记的子仓库 Skill 链接；0.4.x 应接管同源链接。
    $legacyManifestPath = Join-Path $testWorkspace '.devkit/adapter-manifest.json'
    $legacyManifest = Get-Content -LiteralPath $legacyManifestPath -Raw | ConvertFrom-Json
    $legacyManifest.managedAdapters = @($legacyManifest.managedAdapters | Where-Object { $_.path -ne '.agents/skills/backend-domain' })
    Write-DevKitJson -Path $legacyManifestPath -Value $legacyManifest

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
        'backend-domain',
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
    foreach ($coreSkillName in $expectedSkills | Where-Object { $_ -notin @('backend-domain', 'customer-a-delivery', 'workspace-local') }) {
        $coreSkillDirectory = Get-Item -LiteralPath (Join-Path $testWorkspace ".agents/skills/$coreSkillName") -Force
        if (($coreSkillDirectory.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            throw "Core Skill was copied instead of linked: $coreSkillName"
        }
    }
    foreach ($resourcePath in @(
        '.claude/skills/frontend-legacy-ui/SKILL.md',
        '.codex/agents/backend-domain.toml',
        '.claude/agents/frontend-ui.md'
    )) {
        if (-not (Test-Path -LiteralPath (Join-Path $testWorkspace $resourcePath) -PathType Leaf)) {
            throw "Repository AI resource is not discoverable from workspace root: $resourcePath"
        }
    }
    $adapterManifest = Get-Content -LiteralPath (Join-Path $testWorkspace '.devkit/adapter-manifest.json') -Raw | ConvertFrom-Json
    if ([int]$adapterManifest.schemaVersion -ne 3 -or
        @($adapterManifest.managedAdapters | Where-Object { $_.origin -eq 'repository:backend' }).Count -lt 2 -or
        @($adapterManifest.managedAdapters | Where-Object { $_.origin -eq 'repository:frontend' }).Count -lt 2) {
        throw 'Adapter manifest does not record linked backend and frontend AI resources.'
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

    # 新默认流程：最小产物、无三次审批、状态不读取历史 passed。
    & (Join-Path $devKitRoot 'scripts/Start-DevTask.ps1') -WorkspacePath $testWorkspace -TaskId 'PLAN-001' -Title '计划驱动验证' -Track new-project -RequirementSource 'requirements/PLAN-001.md'
    $planTask = Join-Path $testWorkspace '.agent-work/PLAN-001'
    $planManifest = Get-DevKitTaskManifest $planTask
    if ((Get-DevKitTaskWorkflow $planManifest) -ne 'plan-first' -or @($planManifest.approvals.PSObject.Properties).Count -ne 1) {
        throw 'Default workflow should have only the human acceptance record.'
    }
    $expectedPlanFiles = @('task.json', 'WORKFLOW.md', 'PLAN.md', 'TEST-REPORT.md', 'ACCEPTANCE.md')
    $actualPlanFiles = @(Get-ChildItem -LiteralPath $planTask -File | ForEach-Object { $_.Name })
    if (@(Compare-Object $expectedPlanFiles $actualPlanFiles).Count -ne 0) {
        throw 'Default task generated redundant or missing artifacts.'
    }
    function Assert-TaskActionFails {
        param([scriptblock]$Action, [string]$Expected)
        $failure = $null
        try { & $Action } catch { $failure = $_.Exception.Message }
        if ($null -eq $failure -or $failure -notmatch $Expected) {
            throw "Expected failure '$Expected', received '$failure'."
        }
    }
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $planTask -ReadyFor implementation
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $planTask -ReadyFor completion } 'human acceptance'
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') -TaskPath $planTask -Gate spec -Status approved -ApprovedBy smoke-test } 'do not require'
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') -TaskPath $planTask -Gate acceptance -Status approved -ApprovedBy smoke-test } 'decision scope'
    $planText = "# 当前计划`n`n| 切片 | 结果 | 进展 |`n|---|---|---|`n| T-009 | 权限过滤 | 进行中 |`n`n下一步：核对边界。`n"
    Write-DevKitText -Path (Join-Path $planTask 'PLAN.md') -Content $planText
    $beforeEvidence = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId PLAN-001 6>&1 | Out-String)
    if (-not $beforeEvidence.Contains($planText)) { throw 'Status did not display the actual development plan.' }
    $reportBefore = (Get-FileHash -LiteralPath (Join-Path $planTask 'TEST-REPORT.md')).Hash
    & (Join-Path $devKitRoot 'scripts/Invoke-DevQualityGates.ps1') -WorkspacePath $testWorkspace -TaskId PLAN-001
    if ((Get-FileHash -LiteralPath (Join-Path $planTask 'TEST-REPORT.md')).Hash -ne $reportBefore) {
        throw 'Quality runner modified the human handoff summary.'
    }
    if (@(Get-ChildItem -LiteralPath (Join-Path $planTask 'evidence/quality-gates') -Filter REPORT.md -Recurse).Count -ne 1) {
        throw 'Quality runner did not preserve the per-run report.'
    }
    $afterEvidence = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId PLAN-001 6>&1 | Out-String)
    if ($beforeEvidence -ne $afterEvidence) { throw 'Historical quality evidence changed the displayed task progress.' }
    Write-DevKitText -Path (Join-Path $planTask 'evidence/quality-gates/unrelated/quality-summary.json') -Content '{"taskId":"OTHER-001","overallStatus":"passed"}'
    Write-DevKitText -Path (Join-Path $planTask 'evidence/quality-gates/broken/quality-summary.json') -Content '{invalid'
    $afterInvalid = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId PLAN-001 6>&1 | Out-String)
    if ($beforeEvidence -ne $afterInvalid) { throw 'Unrelated or broken historical evidence affected plan display.' }
    & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') -TaskPath $planTask -Gate acceptance -Status approved -ApprovedBy smoke-test -Notes '模拟人工决定，仅用于临时夹具：PLAN-001/T-009；代码夹具版本 1；验证证据见 TEST-REPORT.md；不涉及真实业务验收。'
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $planTask -ReadyFor completion
    & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') -TaskPath $planTask -Gate acceptance -Status revoked -ApprovedBy smoke-test -Notes '模拟撤回：范围已变化，需要重新人工验证。'
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $planTask -ReadyFor completion } 'human acceptance'
    Write-DevKitText -Path (Join-Path $planTask 'TEST-REPORT.md') -Content ''
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $planTask -ReadyFor verification } 'missing or empty'
    $planManifest.workflow = 'unknown-workflow'
    Write-DevKitJson -Path (Join-Path $planTask 'task.json') -Value $planManifest
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId PLAN-001 } 'Unsupported task workflow'

    # 旧工作流保持原审批语义；状态展示不再推断完成阶段。
    & (Join-Path $devKitRoot 'scripts/Start-DevTask.ps1') `
        -WorkspacePath $testWorkspace `
        -TaskId 'NEW-001' `
        -Title 'Smoke new project' -Workflow staged `
        -Track 'new-project' `
        -RequirementSource 'requirements/NEW-001.md'

    $newTask = Join-Path $testWorkspace '.agent-work/NEW-001'
    $newTaskManifest = Get-Content -LiteralPath (Join-Path $newTask 'task.json') -Raw | ConvertFrom-Json
    if ([string]$newTaskManifest.deliveryFramework.version -ne [string](Get-Content -LiteralPath (Join-Path $devKitRoot 'devkit.manifest.json') -Raw | ConvertFrom-Json).version -or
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
    if ($initialStatus -notmatch 'spec=pending' -or $initialStatus -notmatch '流程：staged') {
        throw 'New-project initial status did not identify the requirement/specification stage.'
    }
    if ($initialStatus -match 'pwsh\s+"?\./[A-Za-z]:/') {
        throw 'New-project status generated an invalid relative prefix before an absolute cross-drive path.'
    }
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $newTask -ReadyFor implementation } 'Approval gate'
    foreach ($gate in @('spec', 'design', 'plan')) {
        & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
            -TaskPath $newTask `
            -Gate $gate `
            -Status 'approved' `
            -ApprovedBy 'smoke-test'
    }
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $newTask -ReadyFor 'implementation'
    $implementationStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'NEW-001' 6>&1 | Out-String)
    if ($implementationStatus -notmatch 'plan=approved') {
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
    if ($completedStatus -notmatch '人工验收记录：approved') {
        throw 'New-project status did not advance to completed after acceptance.'
    }

    & (Join-Path $devKitRoot 'scripts/Start-DevTask.ps1') `
        -WorkspacePath $testWorkspace `
        -TaskId 'LEGACY-001' `
        -Title 'Smoke legacy modernization' -Workflow staged `
        -Track 'legacy-modernization' `
        -RequirementSource 'requirements/LEGACY-001.md'
    $legacyTask = Join-Path $testWorkspace '.agent-work/LEGACY-001'
    $oldManifest = Get-DevKitTaskManifest $legacyTask
    $oldManifest.PSObject.Properties.Remove('workflow')
    Write-DevKitJson -Path (Join-Path $legacyTask 'task.json') -Value $oldManifest
    Assert-TaskActionFails { & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $legacyTask -ReadyFor implementation } 'Approval gate'
    $legacyWorkflowContent = Get-Content -LiteralPath (Join-Path $legacyTask 'WORKFLOW.md') -Raw
    if ($legacyWorkflowContent -match '\{\{[A-Z0-9_]+\}\}') {
        throw 'Legacy WORKFLOW.md contains unresolved template tokens.'
    }
    $legacyStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyStatus -notmatch '流程：staged' -or $legacyStatus -notmatch 'spec=pending') {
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
    if ($legacyHandoffStatus -notmatch 'plan=approved') {
        throw 'Legacy status did not advance to new-project handoff asset preparation.'
    }
    & (Join-Path $devKitRoot 'scripts/Invoke-DevQualityGates.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001'
    $legacyAcceptanceStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyAcceptanceStatus -ne $legacyHandoffStatus) {
        throw 'Legacy status did not advance to transformation-package acceptance.'
    }
    & (Join-Path $devKitRoot 'scripts/Set-DevTaskApproval.ps1') `
        -TaskPath $legacyTask `
        -Gate 'acceptance' `
        -Status 'approved' `
        -ApprovedBy 'smoke-test'
    & (Join-Path $devKitRoot 'scripts/Test-DevTask.ps1') -TaskPath $legacyTask -ReadyFor 'completion'
    $legacyCompletedStatus = (& (Join-Path $devKitRoot 'scripts/Get-DevTaskStatus.ps1') -WorkspacePath $testWorkspace -TaskId 'LEGACY-001' 6>&1 | Out-String)
    if ($legacyCompletedStatus -notmatch '人工验收记录：approved' -or $legacyCompletedStatus -notmatch '创建独立的 new-project 任务') {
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

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$workspace = Assert-SafeWorkspacePath $WorkspacePath
$config = Get-DevKitConfig $workspace
$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

if ([int]$config.schemaVersion -ne 2) { $errors.Add("Unsupported config schemaVersion: $($config.schemaVersion)") }

try { $null = Assert-DevKitWorkspaceLock -WorkspacePath $workspace -Config $config }
catch { $errors.Add($_.Exception.Message) }

$repositoryPaths = @{}
foreach ($repository in $config.repositories.PSObject.Properties) {
    $repoPath = Resolve-DevKitPath -BasePath $workspace -Path ([string]$repository.Value.path)
    $repositoryPaths[$repository.Name] = $repoPath
    if (-not (Test-Path -LiteralPath $repoPath -PathType Container)) {
        $message = "Repository '$($repository.Name)' directory not found: $repoPath"
        if ($repository.Value.required -eq $true) { $errors.Add($message) } else { $warnings.Add($message) }
        continue
    }
    if (-not (Test-Path -LiteralPath (Join-Path $repoPath '.git'))) { $warnings.Add("Repository '$($repository.Name)' is not a Git worktree: $repoPath") }
}

foreach ($requiredPath in @('AGENTS.md', 'CLAUDE.md', 'AGENTS.local.example.md', '.devkit/devkit.lock.json', '.devkit/active-context.md', '.devkit/adapter-manifest.json', '.agents/skills', '.claude/skills', '.codex/agents', '.claude/agents', '.agent-work')) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspace $requiredPath))) { $errors.Add("Workspace integration is missing: $requiredPath") }
}

if (-not (Test-Path -LiteralPath (Join-Path $workspace 'AGENTS.local.md') -PathType Leaf)) {
    $warnings.Add('尚未配置 AGENTS.local.md；建议从 AGENTS.local.example.md 复制并填写本机环境。')
}

$canonicalSkillsRoot = Join-Path $workspace '.agents/skills'
$claudeSkillsRoot = Join-Path $workspace '.claude/skills'
$codexAgentsRoot = Join-Path $workspace '.codex/agents'
$claudeAgentsRoot = Join-Path $workspace '.claude/agents'
if ((Test-Path -LiteralPath $canonicalSkillsRoot -PathType Container) -and (Test-Path -LiteralPath $claudeSkillsRoot -PathType Container)) {
    foreach ($canonicalSkill in Get-ChildItem -LiteralPath $canonicalSkillsRoot -Directory) {
        $claudeSkill = Join-Path $claudeSkillsRoot $canonicalSkill.Name
        if (-not (Test-Path -LiteralPath $claudeSkill)) { $errors.Add("Claude skill link missing: $($canonicalSkill.Name)"); continue }
        $item = Get-Item -LiteralPath $claudeSkill -Force
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { $errors.Add("Claude skill is a copied directory instead of a link: $($canonicalSkill.Name)") }
        elseif (-not (Test-Path -LiteralPath (Join-Path $claudeSkill 'SKILL.md') -PathType Leaf)) { $errors.Add("Claude skill link does not resolve to SKILL.md: $($canonicalSkill.Name)") }
    }
}

$devKitRoot = [System.IO.Path]::GetFullPath([string](Get-DevKitLayerState -WorkspacePath $workspace -Config $config).framework.path)
foreach ($coreSkill in Get-ChildItem -LiteralPath (Join-Path $devKitRoot '.agents/skills') -Directory) {
    $workspaceSkill = Join-Path $canonicalSkillsRoot $coreSkill.Name
    $item = Get-Item -LiteralPath $workspaceSkill -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { $errors.Add("Core Skill adapter missing: $($coreSkill.Name)") }
    elseif (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { $errors.Add("Core Skill must be linked instead of copied: $($coreSkill.Name)") }
}

$adapterManifestPath = Join-Path $workspace '.devkit/adapter-manifest.json'
if (Test-Path -LiteralPath $adapterManifestPath -PathType Leaf) {
    try {
        $adapterManifest = Get-DevKitJsonFile -Path $adapterManifestPath -Description 'adapter manifest'
        if ([int]$adapterManifest.schemaVersion -lt 3) { $errors.Add('Adapter manifest is from the copied-resource model. Run Sync-DevKitAdapters.ps1 to migrate to thin adapters.') }
        foreach ($adapter in @($adapterManifest.managedAdapters)) {
            $adapterPath = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace ([string]$adapter.path))
            if (-not (Test-Path -LiteralPath $adapterPath)) { $errors.Add("Managed AI adapter is missing: $($adapter.path)"); continue }
            if ([string]$adapter.kind -in @('skill', 'claude-skill-adapter', 'claude-only-skill')) {
                $item = Get-Item -LiteralPath $adapterPath -Force
                if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { $errors.Add("Managed Skill adapter is copied instead of linked: $($adapter.path)") }
            }
            elseif ([string]$adapter.adapterType -eq 'ManagedCopy') {
                $warnings.Add("Agent adapter uses a managed copy because file links were unavailable: $($adapter.path). Enable Windows Developer Mode and re-sync with -RequireSymbolicLinks for zero-copy adapters.")
            }
        }
    }
    catch { $errors.Add($_.Exception.Message) }
}

foreach ($repository in $config.repositories.PSObject.Properties) {
    $aiResourcesProperty = $repository.Value.PSObject.Properties['aiResources']
    if ($null -ne $aiResourcesProperty -and $aiResourcesProperty.Value -eq $false) { continue }
    $repoPath = $repositoryPaths[$repository.Name]
    if (-not (Test-Path -LiteralPath $repoPath -PathType Container)) { continue }

    $repoCanonicalSkills = Join-Path $repoPath '.agents/skills'
    if (Test-Path -LiteralPath $repoCanonicalSkills -PathType Container) {
        foreach ($skill in Get-ChildItem -LiteralPath $repoCanonicalSkills -Directory) {
            if (-not (Test-Path -LiteralPath (Join-Path $canonicalSkillsRoot "$($skill.Name)/SKILL.md") -PathType Leaf)) { $errors.Add("Repository Skill is not discoverable from workspace root: $($repository.Name)/$($skill.Name)") }
        }
    }
    $repoClaudeSkills = Join-Path $repoPath '.claude/skills'
    if (Test-Path -LiteralPath $repoClaudeSkills -PathType Container) {
        foreach ($skill in Get-ChildItem -LiteralPath $repoClaudeSkills -Directory) {
            if (-not (Test-Path -LiteralPath (Join-Path $claudeSkillsRoot "$($skill.Name)/SKILL.md") -PathType Leaf)) { $errors.Add("Repository Claude Skill is not discoverable from workspace root: $($repository.Name)/$($skill.Name)") }
        }
    }
    foreach ($agent in @(Get-ChildItem -LiteralPath (Join-Path $repoPath '.codex/agents') -Filter '*.toml' -File -ErrorAction SilentlyContinue)) {
        if (-not (Test-Path -LiteralPath (Join-Path $codexAgentsRoot $agent.Name) -PathType Leaf)) { $errors.Add("Repository Codex Agent is not discoverable from workspace root: $($repository.Name)/$($agent.Name)") }
    }
    foreach ($agent in @(Get-ChildItem -LiteralPath (Join-Path $repoPath '.claude/agents') -Filter '*.md' -File -ErrorAction SilentlyContinue)) {
        if (-not (Test-Path -LiteralPath (Join-Path $claudeAgentsRoot $agent.Name) -PathType Leaf)) { $errors.Add("Repository Claude Agent is not discoverable from workspace root: $($repository.Name)/$($agent.Name)") }
    }
}

foreach ($gate in @($config.qualityGates | Where-Object { $_.enabled -eq $true })) {
    if ($null -eq $config.repositories.PSObject.Properties[[string]$gate.repository]) { $errors.Add("Quality gate '$($gate.name)' references unknown repository '$($gate.repository)'."); continue }
    $repoPath = Get-DevKitRepositoryPath -WorkspacePath $workspace -Config $config -RepositoryName ([string]$gate.repository)
    $executable = [string]$gate.executable
    $isPath = [System.IO.Path]::IsPathRooted($executable) -or $executable.StartsWith('.') -or $executable.Contains('/') -or $executable.Contains('\')
    if ($isPath) {
        $candidate = Resolve-DevKitPath -BasePath $repoPath -Path $executable
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { $errors.Add("Enabled quality gate '$($gate.name)' executable not found: $candidate") }
    }
    elseif ($null -eq (Get-Command $executable -ErrorAction SilentlyContinue)) { $errors.Add("Enabled quality gate '$($gate.name)' command not found on PATH: $executable") }
}

foreach ($warning in $warnings) { Write-Warning $warning }
if ($errors.Count -gt 0) {
    foreach ($problem in $errors) { Write-Error $problem }
    throw "Workspace validation failed with $($errors.Count) error(s)."
}
Write-Host "Workspace validation passed with $($warnings.Count) warning(s): $workspace"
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

if ([int]$config.schemaVersion -ne 2) {
    $errors.Add("Unsupported config schemaVersion: $($config.schemaVersion)")
}

try {
    $null = Assert-DevKitWorkspaceLock -WorkspacePath $workspace -Config $config
}
catch {
    $errors.Add($_.Exception.Message)
}

foreach ($repository in $config.repositories.PSObject.Properties) {
    $repoPath = Resolve-DevKitPath -BasePath $workspace -Path ([string]$repository.Value.path)
    if (-not (Test-Path -LiteralPath $repoPath -PathType Container)) {
        $message = "Repository '$($repository.Name)' directory not found: $repoPath"
        if ($repository.Value.required -eq $true) { $errors.Add($message) } else { $warnings.Add($message) }
        continue
    }
    if (-not (Test-Path -LiteralPath (Join-Path $repoPath '.git'))) {
        $warnings.Add("Repository '$($repository.Name)' is not a Git worktree: $repoPath")
    }
}

foreach ($requiredPath in @('AGENTS.md', 'CLAUDE.md', 'AGENTS.local.example.md', '.devkit/devkit.lock.json', '.devkit/active-context.md', '.agents/skills', '.claude/skills', '.codex/agents', '.claude/agents', '.agent-work')) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspace $requiredPath))) {
        $errors.Add("Workspace integration is missing: $requiredPath")
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $workspace 'AGENTS.local.md') -PathType Leaf)) {
    $warnings.Add('尚未配置 AGENTS.local.md；建议从 AGENTS.local.example.md 复制并填写本机环境。')
}

$canonicalSkillsRoot = Join-Path $workspace '.agents/skills'
$claudeSkillsRoot = Join-Path $workspace '.claude/skills'
if ((Test-Path -LiteralPath $canonicalSkillsRoot -PathType Container) -and (Test-Path -LiteralPath $claudeSkillsRoot -PathType Container)) {
    foreach ($canonicalSkill in Get-ChildItem -LiteralPath $canonicalSkillsRoot -Directory) {
        $claudeSkill = Join-Path $claudeSkillsRoot $canonicalSkill.Name
        if (-not (Test-Path -LiteralPath $claudeSkill)) {
            $errors.Add("Claude skill link missing: $($canonicalSkill.Name)")
            continue
        }
        $item = Get-Item -LiteralPath $claudeSkill -Force
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            $errors.Add("Claude skill is a copied directory instead of a link: $($canonicalSkill.Name)")
        }
        elseif (-not (Test-Path -LiteralPath (Join-Path $claudeSkill 'SKILL.md') -PathType Leaf)) {
            $errors.Add("Claude skill link does not resolve to SKILL.md: $($canonicalSkill.Name)")
        }
    }
}

foreach ($gate in @($config.qualityGates | Where-Object { $_.enabled -eq $true })) {
    if ($null -eq $config.repositories.PSObject.Properties[[string]$gate.repository]) {
        $errors.Add("Quality gate '$($gate.name)' references unknown repository '$($gate.repository)'.")
        continue
    }
    $repoPath = Get-DevKitRepositoryPath -WorkspacePath $workspace -Config $config -RepositoryName ([string]$gate.repository)
    $executable = [string]$gate.executable
    $isPath = [System.IO.Path]::IsPathRooted($executable) -or $executable.StartsWith('.') -or $executable.Contains('/') -or $executable.Contains('\')
    if ($isPath) {
        $candidate = Resolve-DevKitPath -BasePath $repoPath -Path $executable
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $errors.Add("Enabled quality gate '$($gate.name)' executable not found: $candidate")
        }
    }
    elseif ($null -eq (Get-Command $executable -ErrorAction SilentlyContinue)) {
        $errors.Add("Enabled quality gate '$($gate.name)' command not found on PATH: $executable")
    }
}

foreach ($warning in $warnings) { Write-Warning $warning }
if ($errors.Count -gt 0) {
    foreach ($problem in $errors) { Write-Error $problem }
    throw "Workspace validation failed with $($errors.Count) error(s)."
}

Write-Host "Workspace validation passed with $($warnings.Count) warning(s): $workspace"

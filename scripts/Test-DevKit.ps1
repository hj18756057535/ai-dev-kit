[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$devKitRoot = Get-DevKitRoot
$errors = [System.Collections.Generic.List[string]]::new()

$requiredPaths = @(
    'README.md',
    'AGENTS.md',
    'CLAUDE.md',
    'devkit.manifest.json',
    'profiles/base/devkit-pack.json',
    'profiles/base/rules.md',
    'templates/workspace/devkit.config.json',
    'templates/workspace/AGENTS.md',
    'templates/workspace/AGENTS.local.example.md',
    'templates/workspace/CLAUDE.md',
    'templates/task/new-project/WORKFLOW.md',
    'templates/task/legacy-modernization/WORKFLOW.md',
    'templates/task/legacy-modernization/LEGACY-BASELINE.md',
    'templates/task/legacy-modernization/LEGACY-KNOWLEDGE.md',
    'templates/task/legacy-modernization/TRANSFORMATION-BRIEF.md',
    'scripts/Get-DevTaskStatus.ps1',
    'scripts/New-DevKitPack.ps1',
    '.codex/config.toml',
    '.codex/agents/repo-explorer.toml',
    '.codex/agents/legacy-analyst.toml',
    '.codex/agents/quality-reviewer.toml',
    '.codex/agents/test-analyst.toml',
    '.claude/agents/repo-explorer.md',
    '.claude/agents/legacy-analyst.md',
    '.claude/agents/quality-reviewer.md',
    '.claude/agents/test-analyst.md'
)
foreach ($path in $requiredPaths) {
    if (-not (Test-Path -LiteralPath (Join-Path $devKitRoot $path))) {
        $errors.Add("Required framework path missing: $path")
    }
}

$skillNames = @(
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
    'review-and-verify-change'
)
foreach ($skillName in $skillNames) {
    $skillDirectory = Join-Path $devKitRoot ".agents/skills/$skillName"
    $skillPath = Join-Path $skillDirectory 'SKILL.md'
    $metadataPath = Join-Path $skillDirectory 'agents/openai.yaml'
    $claudeSkillLink = Join-Path $devKitRoot ".claude/skills/$skillName"
    foreach ($path in @($skillPath, $metadataPath)) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $errors.Add("Skill file missing: $path")
        }
    }
    if (-not (Test-Path -LiteralPath $claudeSkillLink)) {
        $errors.Add("Claude skill link missing: $claudeSkillLink")
    }
    else {
        $claudeSkillItem = Get-Item -LiteralPath $claudeSkillLink -Force
        if (($claudeSkillItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            $errors.Add("Claude skill adapter must be a symbolic link or junction: $skillName")
        }
        elseif (-not (Test-Path -LiteralPath (Join-Path $claudeSkillLink 'SKILL.md') -PathType Leaf)) {
            $errors.Add("Claude skill link does not resolve to SKILL.md: $skillName")
        }
    }
    if (-not (Test-Path -LiteralPath $skillPath)) { continue }

    $content = Get-Content -LiteralPath $skillPath -Raw
    if ($content -match '(?i)\bTODO\b|\[TODO') {
        $errors.Add("Skill still contains TODO text: $skillName")
    }
    if ($content -notmatch "(?ms)\A---\r?\nname:\s*$([regex]::Escape($skillName))\r?\ndescription:\s*\S.+?\r?\n---") {
        $errors.Add("Skill frontmatter is invalid or name does not match folder: $skillName")
    }

    foreach ($match in [regex]::Matches($content, '\]\((references/[^)]+)\)')) {
        $referencePath = Join-Path $skillDirectory $match.Groups[1].Value
        if (-not (Test-Path -LiteralPath $referencePath -PathType Leaf)) {
            $errors.Add("Skill reference missing for ${skillName}: $($match.Groups[1].Value)")
        }
    }

    if (Test-Path -LiteralPath $metadataPath) {
        $metadata = Get-Content -LiteralPath $metadataPath -Raw
        if ($metadata -notmatch [regex]::Escape("`$$skillName")) {
            $errors.Add("openai.yaml default prompt must mention `$$skillName")
        }
    }
}

$tokens = @{
    WORKSPACE_NAME = 'validation-workspace'
    DEVKIT_PATH = 'ai-dev-kit'
    REQUIREMENTS_PATH = 'requirements'
    BACKEND_PATH = 'backend'
    FRONTEND_PATH = 'frontend'
    TASK_ID = 'VALIDATE-001'
    TASK_TITLE = '中文模板校验'
    TRACK = 'new-project'
    REQUIREMENT_SOURCE = 'requirements/VALIDATE-001.md'
    CREATED_AT = [DateTimeOffset]::Now.ToString('o')
    DEVKIT_COMMAND_PATH = './ai-dev-kit'
    DEVKIT_VERSION = '0.3.0'
    PROFILE_NAME = 'base'
    PROFILE_VERSION = '1.0.0'
    PROFILE_PATH = './ai-dev-kit/profiles/base'
}
$configContent = Get-Content -LiteralPath (Join-Path $devKitRoot 'templates/workspace/devkit.config.json') -Raw
foreach ($token in $tokens.GetEnumerator()) {
    $placeholder = '{{' + [string]$token.Key + '}}'
    $configContent = $configContent.Replace($placeholder, [string]$token.Value)
}
if ($configContent -match '\{\{[A-Z0-9_]+\}\}') {
    $errors.Add('Workspace config template contains unresolved tokens after expansion.')
}
try {
    $null = $configContent | ConvertFrom-Json
}
catch {
    $errors.Add("Workspace config template is not valid JSON after token expansion: $($_.Exception.Message)")
}

foreach ($manifestSpec in @(
    @{ Path = (Join-Path $devKitRoot 'devkit.manifest.json'); Kind = 'framework' },
    @{ Path = (Join-Path $devKitRoot 'profiles/base/devkit-pack.json'); Kind = 'profile' }
)) {
    try {
        $manifest = Get-Content -LiteralPath $manifestSpec.Path -Raw | ConvertFrom-Json
        if ([int]$manifest.schemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$manifest.version)) {
            $errors.Add("Invalid $($manifestSpec.Kind) version manifest: $($manifestSpec.Path)")
        }
        if ($manifestSpec.Kind -eq 'profile' -and [string]$manifest.kind -ne 'profile') {
            $errors.Add("Base pack must declare kind 'profile': $($manifestSpec.Path)")
        }
    }
    catch {
        $errors.Add("Invalid JSON manifest at $($manifestSpec.Path): $($_.Exception.Message)")
    }
}

$userFacingTemplates = @(
    Get-ChildItem -LiteralPath (Join-Path $devKitRoot 'templates/task') -Filter '*.md' -File -Recurse
    Get-ChildItem -LiteralPath (Join-Path $devKitRoot 'templates/workspace') -Filter '*.md' -File
)
foreach ($template in $userFacingTemplates) {
    $templateContent = Get-Content -LiteralPath $template.FullName -Raw
    foreach ($token in $tokens.GetEnumerator()) {
        $placeholder = '{{' + [string]$token.Key + '}}'
        $templateContent = $templateContent.Replace($placeholder, [string]$token.Value)
    }
    if ($templateContent -match '\{\{[A-Z0-9_]+\}\}') {
        $errors.Add("Template contains unresolved tokens after expansion: $($template.FullName)")
    }
    if ($templateContent -notmatch '[\p{IsCJKUnifiedIdeographs}]') {
        $errors.Add("User-facing Markdown template must contain Chinese guidance: $($template.FullName)")
    }
}

$powerShellScripts = Get-ChildItem -LiteralPath (Join-Path $devKitRoot 'scripts') -Filter '*.ps1' -File
foreach ($script in $powerShellScripts) {
    $tokensFound = $null
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$tokensFound, [ref]$parseErrors)
    foreach ($parseError in @($parseErrors)) {
        $errors.Add("PowerShell parse error in $($script.Name) at line $($parseError.Extent.StartLineNumber): $($parseError.Message)")
    }
}

if ($errors.Count -gt 0) {
    foreach ($problem in $errors) { Write-Error $problem }
    throw "Dev Kit validation failed with $($errors.Count) error(s)."
}

Write-Host "Dev Kit validation passed: $devKitRoot"

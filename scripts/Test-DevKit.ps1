#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$kitRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$problems = [Collections.Generic.List[string]]::new()
$required = @('README.md', 'AGENTS.md', 'CLAUDE.md',
    'docs/usage.md', 'docs/adoption.md', 'templates/AGENTS.md', 'templates/CLAUDE.md', 'templates/AGENTS.local.example.md',
    'scripts/Initialize-Project.ps1', 'tests/smoke.ps1',
    '.agents/skills/aidev-manage-development/SKILL.md', '.agents/skills/aidev-keep-changes-simple/SKILL.md',
    '.agents/skills/aidev-manage-development/assets/PRODUCT.md', '.agents/skills/aidev-manage-development/assets/DESIGN.md',
    '.agents/skills/aidev-manage-development/assets/PLAN.md', '.agents/skills/fii-ppt/SKILL.md')
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $kitRoot $relative) -PathType Leaf)) {
        $problems.Add("Missing file: $relative")
    }
}
$skillRoot = Join-Path $kitRoot '.agents/skills'
$skills = @(Get-ChildItem -LiteralPath $skillRoot -Directory)
foreach ($skill in $skills) {
    if ($skill.Name -cne 'fii-ppt' -and $skill.Name -notmatch '^aidev-[a-z0-9]+(?:-[a-z0-9]+)*$') {
        $problems.Add("Development Skills must use the aidev- namespace: $($skill.Name)")
    }
    if (-not (Test-Path -LiteralPath (Join-Path $skill.FullName 'SKILL.md') -PathType Leaf)) {
        $problems.Add("Missing Skill entry point: $($skill.Name)")
        continue
    }
    $content = Get-Content -LiteralPath (Join-Path $skill.FullName 'SKILL.md') -Raw -Encoding utf8
    if ($content -notmatch "(?s)\A---\r?\nname: $([regex]::Escape($skill.Name))\r?\ndescription: [^\r\n]+\r?\n---") {
        $problems.Add("Invalid Skill frontmatter: $($skill.Name)")
    }
    $metadataPath = Join-Path $skill.FullName 'agents/openai.yaml'
    if (-not (Test-Path -LiteralPath $metadataPath -PathType Leaf)) {
        $problems.Add("Missing skill metadata: $($skill.Name)")
    }
    elseif ((Get-Content -LiteralPath $metadataPath -Raw -Encoding utf8) -notmatch [regex]::Escape('$' + $skill.Name)) {
        $problems.Add("Metadata must reference its Skill: $($skill.Name)")
    }
    # Local junctions and ordinary files in Git clones are both valid adapters.
    $adapterPath = Join-Path $kitRoot ".claude/skills/$($skill.Name)"
    $sourceFiles = @(Get-ChildItem -LiteralPath $skill.FullName -File -Recurse)
    foreach ($source in $sourceFiles) {
        $relative = [IO.Path]::GetRelativePath($skill.FullName, $source.FullName)
        $adapterFile = Join-Path $adapterPath $relative
        if (-not (Test-Path -LiteralPath $adapterFile -PathType Leaf) -or
            (Get-FileHash -LiteralPath $source.FullName).Hash -ne (Get-FileHash -LiteralPath $adapterFile).Hash) {
            $problems.Add("Claude adapter missing or differs: $($skill.Name)/$relative")
        }
    }
}

$markdown = @(
    Get-ChildItem -LiteralPath $kitRoot -Filter '*.md' -File
    foreach ($folder in @('docs', 'templates', '.agents/skills')) {
        Get-ChildItem -LiteralPath (Join-Path $kitRoot $folder) -Filter '*.md' -File -Recurse
    }
)
$utf8 = [Text.UTF8Encoding]::new($false, $true)
foreach ($file in $markdown) {
    try { $content = $utf8.GetString([IO.File]::ReadAllBytes($file.FullName)) }
    catch { $problems.Add("Invalid UTF-8: $($file.FullName)"); continue }
    foreach ($match in [regex]::Matches($content, '\]\(([^)\s]+)\)')) {
        $target = $match.Groups[1].Value
        if ($target -match '^[a-zA-Z][a-zA-Z0-9+.-]*:|^#') { continue }
        $target = [Uri]::UnescapeDataString(($target -split '#')[0])
        if ($target -and -not (Test-Path -LiteralPath (Join-Path $file.DirectoryName $target))) {
            $problems.Add("Broken link in $($file.FullName): $target")
        }
    }
}
foreach ($folder in @('scripts', 'tests')) {
    foreach ($script in Get-ChildItem -LiteralPath (Join-Path $kitRoot $folder) -Filter '*.ps1' -File -Recurse) {
        $parseTokens = $null
        $parseErrors = $null
        $null = [Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$parseTokens, [ref]$parseErrors)
        foreach ($parseError in $parseErrors) {
            $problems.Add("PowerShell parse error: $($script.FullName):$($parseError.Extent.StartLineNumber): $($parseError.Message)")
        }
    }
}
if ($problems.Count) { throw ($problems -join [Environment]::NewLine) }
Write-Host "Dev Kit validation passed: $($skills.Count) skills, $($markdown.Count) Markdown files; adapters, local links, UTF-8 and PowerShell syntax."

#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$kitRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$installer = Join-Path $kitRoot 'scripts/Initialize-Project.ps1'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('devkit-smoke-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $testRoot
$links = [Collections.Generic.List[string]]::new()
function Assert-True($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Assert-Fails([scriptblock]$Action, [string]$Message) {
    $failed = $false
    try { & $Action | Out-Null } catch { $failed = $true }
    Assert-True $failed $Message
}
function New-TestProject([string]$Name) {
    $path = Join-Path $testRoot $Name
    $null = New-Item -ItemType Directory -Path $path
    return $path
}
function Register-TestAdapters([string]$Project) {
    foreach ($skill in Get-ChildItem -LiteralPath (Join-Path $kitRoot '.agents/skills') -Directory -Filter 'aidev-*') {
        $links.Add((Join-Path $Project ".claude/skills/$($skill.Name)"))
    }
}
try {
    $both = New-TestProject 'both'
    $localEnvironment = Join-Path $both 'AGENTS.local.md'
    Set-Content -LiteralPath $localEnvironment -Value 'Existing verified local environment' -Encoding utf8
    $localEnvironmentHash = (Get-FileHash -LiteralPath $localEnvironment).Hash
    Register-TestAdapters $both
    $null = New-Item -ItemType Directory -Path (Join-Path $both '.claude/skills/other-tool')
    Set-Content -LiteralPath (Join-Path $both '.claude/skills/other-tool/rule.md') -Value 'other tool rules' -Encoding utf8
    & $installer -ProjectPath $both
    $productTemplate = Join-Path $both '.agents/skills/aidev-manage-development/assets/PRODUCT.md'
    Assert-True (Test-Path -LiteralPath $productTemplate) 'Project did not receive the product template.'
    Assert-True (Test-Path -LiteralPath (Join-Path $both '.agents/skills/aidev-manage-development/assets/DESIGN.md')) 'Project did not receive the corresponding development design template.'
    Assert-True (Test-Path -LiteralPath (Join-Path $both 'AGENTS.local.example.md')) 'Local environment example was not installed.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $both 'docs'))) 'Initialization should not generate empty product documents.'
    $adapter = Get-Item -LiteralPath (Join-Path $both '.claude/skills/aidev-manage-development') -Force
    Assert-True ($adapter.ResolveLinkTarget($true).FullName -eq (Join-Path $both '.agents/skills/aidev-manage-development')) 'Claude does not resolve to project canonical skills.'
    Assert-True ((Get-Content -LiteralPath (Join-Path $both '.claude/skills/other-tool/rule.md') -Raw -Encoding utf8).Trim() -eq 'other tool rules') 'Unrelated Claude skill was changed.'
    $before = (Get-FileHash -LiteralPath $productTemplate).Hash
    $writeTime = (Get-Item -LiteralPath $productTemplate).LastWriteTimeUtc
    & $installer -ProjectPath $both
    Assert-True ((Get-Item -LiteralPath $productTemplate).LastWriteTimeUtc -eq $writeTime) 'Repeat initialization rewrote identical files.'
    Assert-True ((Get-FileHash -LiteralPath $productTemplate).Hash -eq $before) 'Repeat initialization changed skill content.'
    Assert-True ((Get-FileHash -LiteralPath $localEnvironment).Hash -eq $localEnvironmentHash) 'Initialization changed the existing local environment.'

    $codex = New-TestProject 'codex'
    $null = New-Item -ItemType Directory -Path (Join-Path $codex '.agents/skills/custom')
    Set-Content -LiteralPath (Join-Path $codex '.agents/skills/custom/rule.md') -Value 'existing project rule' -Encoding utf8
    & $installer -ProjectPath $codex -Tool Codex
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $codex 'AGENTS.local.md'))) 'Initialization fabricated a local environment file.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $codex '.claude'))) 'Codex-only initialization wrote Claude files.'
    Assert-True ((Get-Content -LiteralPath (Join-Path $codex '.agents/skills/custom/rule.md') -Raw -Encoding utf8).Trim() -eq 'existing project rule') 'Unrelated project skill was changed.'

    $claude = New-TestProject 'claude'
    Register-TestAdapters $claude
    & $installer -ProjectPath $claude -Tool Claude
    foreach ($project in @($both, $codex, $claude)) {
        foreach ($folder in @('.agents', '.claude')) {
            $pptPath = Join-Path $project "$folder/skills/fii-ppt"
            Assert-True (-not (Test-Path -LiteralPath $pptPath)) "Unexpected FII PPT installation at $pptPath"
        }
    }
    Assert-True (Test-Path -LiteralPath (Join-Path $claude 'AGENTS.md')) 'Claude instructions reference a missing AGENTS.md.'

    $preview = New-TestProject 'preview'
    & $installer -ProjectPath $preview -WhatIf
    Assert-True (@(Get-ChildItem -LiteralPath $preview -Force).Count -eq 0) 'WhatIf wrote files.'

    $conflict = New-TestProject 'rules-conflict'
    Set-Content -LiteralPath (Join-Path $conflict 'AGENTS.md') -Value 'user rules' -Encoding utf8
    Assert-Fails { & $installer -ProjectPath $conflict } 'Different project rules should block initialization.'
    Assert-True (@(Get-ChildItem -LiteralPath $conflict -Force).Count -eq 1) 'Conflict preflight partially installed files.'
    Assert-True ((Get-Content -LiteralPath (Join-Path $conflict 'AGENTS.md') -Raw -Encoding utf8).Trim() -eq 'user rules') 'Existing rules overwritten.'

    Set-Content -LiteralPath $productTemplate -Value 'project-specific skill' -Encoding utf8
    Assert-Fails { & $installer -ProjectPath $both } 'Changed same-name skill should block installation.'
    Assert-True ((Get-Content -LiteralPath $productTemplate -Raw -Encoding utf8).Trim() -eq 'project-specific skill') 'Changed project skill overwritten.'

    $directoryConflict = New-TestProject 'directory-conflict'
    $null = New-Item -ItemType Directory -Path (Join-Path $directoryConflict 'AGENTS.md')
    Assert-Fails { & $installer -ProjectPath $directoryConflict } 'A directory at a file destination should be rejected.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $directoryConflict '.agents'))) 'Directory conflict wrote skills.'

    $redirect = New-TestProject 'redirect'
    $external = New-TestProject 'external'
    $redirectPath = Join-Path $redirect '.agents'
    $links.Add($redirectPath)
    $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
    $null = New-Item -ItemType $linkType -Path $redirectPath -Target $external
    Assert-Fails { & $installer -ProjectPath $redirect -Tool Codex } 'Installation followed an existing redirected skill directory.'
    Assert-True (@(Get-ChildItem -LiteralPath $external -Force).Count -eq 0) 'Installation wrote outside the selected project.'

    Assert-Fails { & $installer -ProjectPath $kitRoot } 'Installation into the Kit itself should be rejected.'

    $node = Get-Command node -ErrorAction Stop
    $inspector = Join-Path $kitRoot '.agents/skills/aidev-consume-openapi-contract/scripts/inspect-openapi.mjs'
    $fixtures = Join-Path $kitRoot 'tests/fixtures/openapi'
    $summaryText = & $node.Source $inspector summary --input (Join-Path $fixtures 'swagger2.json')
    Assert-True ($LASTEXITCODE -eq 0) 'Swagger inspector execution failed.'
    $summary = $summaryText | ConvertFrom-Json
    Assert-True ($summary.specification.version -eq '2.0' -and $summary.operationCount -eq 1) 'Swagger summary changed.'
    $diffText = & $node.Source $inspector diff --before (Join-Path $fixtures 'openapi32.json') --after (Join-Path $fixtures 'openapi32-next.json')
    Assert-True ($LASTEXITCODE -eq 0) 'OpenAPI diff execution failed.'
    $diff = $diffText | ConvertFrom-Json
    Assert-True ($diff.after.specification.version -eq '3.2.0' -and $diff.operations.added[0] -eq 'GET /pets/{id}') 'OpenAPI difference was not detected.'
    Write-Host 'Smoke passed: tool modes, repeat install, WhatIf, conflicts, preserved custom files, redirected paths and OpenAPI fixtures.'
}
finally {
    # Remove only links created by this test before deleting its own temporary tree.
    foreach ($link in $links) {
        $item = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            if (-not $item.FullName.StartsWith($testRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test link cleanup.' }
            Remove-Item -LiteralPath $item.FullName -Force
        }
    }
    $resolvedRoot = [IO.Path]::GetFullPath($testRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $resolvedRoot.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolvedRoot) -notmatch '^devkit-smoke-[0-9a-f]{32}$') { throw 'Unsafe test cleanup path.' }
    Remove-Item -LiteralPath $resolvedRoot -Recurse -Force
}

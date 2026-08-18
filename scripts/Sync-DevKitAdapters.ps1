[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [switch]$ReplaceClaudeSkillAdapters,
    [switch]$RequireSymbolicLinks,
    [switch]$AcceptSourceChanges
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$workspace = Assert-SafeWorkspacePath $WorkspacePath
$devKitRoot = Get-DevKitRoot
if (-not (Test-Path -LiteralPath $workspace)) {
    New-Item -ItemType Directory -Path $workspace -Force | Out-Null
}
$config = Get-DevKitConfig $workspace
$layerState = Get-DevKitLayerState -WorkspacePath $workspace -Config $config
if (-not ([System.IO.Path]::GetFullPath([string]$layerState.framework.path)).Equals($devKitRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "This synchronization script comes from '$devKitRoot', but the workspace pins '$($layerState.framework.path)'. Run the script from the pinned Dev Kit checkout."
}

$releaseParts = [System.Collections.Generic.List[string]]::new()
$releaseParts.Add("framework@$($layerState.framework.version)")
$releaseParts.Add("profile:$($layerState.profile.name)@$($layerState.profile.version)")
foreach ($extensionState in $layerState.extensions) {
    $releaseParts.Add("extension:$($extensionState.name)@$($extensionState.version)")
}
$releaseSet = [string]::Join('|', $releaseParts)
$lockPath = Join-Path $workspace '.devkit/devkit.lock.json'
if (Test-Path -LiteralPath $lockPath -PathType Leaf) {
    $existingLock = Get-DevKitJsonFile -Path $lockPath -Description 'Dev Kit workspace lock'
    if ([string]$existingLock.releaseSet -eq $releaseSet -and
        [string]$existingLock.stateSha256 -ne [string]$layerState.stateSha256 -and
        -not $AcceptSourceChanges) {
        throw 'Framework or pack content changed without a version change. Review it, then re-run with -AcceptSourceChanges for intentional feature-branch development, or bump the source version.'
    }
}

$oldAdapterManifestPath = Join-Path $workspace '.devkit/adapter-manifest.json'
if (Test-Path -LiteralPath $oldAdapterManifestPath -PathType Leaf) {
    $oldAdapterManifest = Get-DevKitJsonFile -Path $oldAdapterManifestPath -Description 'adapter manifest'
    foreach ($oldPackSkill in @($oldAdapterManifest.managedPackSkillLinks)) {
        $oldSkillPath = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace ([string]$oldPackSkill.path))
        if (Test-Path -LiteralPath $oldSkillPath) {
            $oldSkillItem = Get-Item -LiteralPath $oldSkillPath -Force
            if (($oldSkillItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
                throw "Previously managed pack skill is no longer a link and will not be overwritten: $oldSkillPath"
            }
            Remove-Item -LiteralPath $oldSkillPath -Force
        }
        $oldClaudePath = Join-Path $workspace ".claude/skills/$($oldPackSkill.name)"
        if (Test-Path -LiteralPath $oldClaudePath) {
            $oldClaudeItem = Get-Item -LiteralPath $oldClaudePath -Force
            if (($oldClaudeItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                Remove-Item -LiteralPath $oldClaudePath -Force
            }
        }
    }
}

$managedCopies = @(
    @{ Source = (Join-Path $devKitRoot '.agents/skills'); Destination = (Join-Path $workspace '.agents/skills') },
    @{ Source = (Join-Path $devKitRoot '.codex/agents'); Destination = (Join-Path $workspace '.codex/agents') },
    @{ Source = (Join-Path $devKitRoot '.claude/agents'); Destination = (Join-Path $workspace '.claude/agents') }
)

foreach ($copy in $managedCopies) {
    $destination = Assert-PathWithin -ParentPath $workspace -ChildPath $copy.Destination
    $source = [System.IO.Path]::GetFullPath($copy.Source)
    if ($source.Equals($destination, [System.StringComparison]::OrdinalIgnoreCase)) {
        continue
    }
    Copy-DevKitDirectoryContents -SourcePath $copy.Source -DestinationPath $destination
}

$canonicalSkillsRoot = Join-Path $workspace '.agents/skills'
$coreSkillNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($coreSkill in Get-ChildItem -LiteralPath (Join-Path $devKitRoot '.agents/skills') -Directory) {
    $null = $coreSkillNames.Add($coreSkill.Name)
}
$packSkillLinks = [System.Collections.Generic.List[object]]::new()
$packSkillNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$packLayers = @($layerState.profile) + @($layerState.extensions)
foreach ($packLayer in $packLayers) {
    $packSkillsRoot = Join-Path ([string]$packLayer.path) 'skills'
    if (-not (Test-Path -LiteralPath $packSkillsRoot -PathType Container)) { continue }
    foreach ($packSkill in Get-ChildItem -LiteralPath $packSkillsRoot -Directory) {
        if ($coreSkillNames.Contains($packSkill.Name)) {
            throw "Pack '$($packLayer.name)' skill '$($packSkill.Name)' collides with a core Skill. Core Skills cannot be overridden."
        }
        if (-not $packSkillNames.Add($packSkill.Name)) {
            throw "Duplicate Skill name across configured Profile/Extensions: $($packSkill.Name)"
        }
        if (-not (Test-Path -LiteralPath (Join-Path $packSkill.FullName 'SKILL.md') -PathType Leaf)) {
            throw "Pack Skill is missing SKILL.md: $($packSkill.FullName)"
        }
        $destination = Assert-PathWithin -ParentPath $canonicalSkillsRoot -ChildPath (Join-Path $canonicalSkillsRoot $packSkill.Name)
        if (Test-Path -LiteralPath $destination) {
            throw "Pack Skill '$($packSkill.Name)' collides with an unmanaged workspace Skill: $destination"
        }
        $createdPackLink = New-DevKitDirectoryLink -LinkPath $destination -TargetPath $packSkill.FullName -RequireSymbolicLink:$RequireSymbolicLinks
        $packSkillLinks.Add([pscustomobject][ordered]@{
            name = $packSkill.Name
            layer = [string]$packLayer.name
            path = [System.IO.Path]::GetRelativePath($workspace, $destination).Replace('\', '/')
            source = $packSkill.FullName.Replace('\', '/')
            linkType = [string]$createdPackLink.LinkType
        })
    }
}

$claudeSkillsRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace '.claude/skills')
if (-not (Test-Path -LiteralPath $claudeSkillsRoot)) {
    New-Item -ItemType Directory -Path $claudeSkillsRoot -Force | Out-Null
}

$linkRecords = [System.Collections.Generic.List[object]]::new()
foreach ($canonicalSkill in Get-ChildItem -LiteralPath $canonicalSkillsRoot -Directory) {
    $linkPath = Assert-PathWithin -ParentPath $claudeSkillsRoot -ChildPath (Join-Path $claudeSkillsRoot $canonicalSkill.Name)
    if (Test-Path -LiteralPath $linkPath) {
        $existing = Get-Item -LiteralPath $linkPath -Force
        $isLink = ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
        if (-not $isLink -and -not $ReplaceClaudeSkillAdapters) {
            Write-Warning "Keeping existing Claude skill directory '$linkPath'. Re-run with -ReplaceClaudeSkillAdapters to back it up and replace it with a link."
            continue
        }

        if ($ReplaceClaudeSkillAdapters) {
            if (-not $isLink) {
                $backupId = [DateTimeOffset]::Now.ToString('yyyyMMdd-HHmmss-fff')
                $backupRoot = Join-Path $workspace ".devkit/backups/$backupId/claude-skills"
                New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
                Copy-Item -LiteralPath $linkPath -Destination $backupRoot -Recurse -Force
                Remove-Item -LiteralPath $linkPath -Recurse -Force
            }
            else {
                Remove-Item -LiteralPath $linkPath -Force
            }
        }
        else {
            $linkRecords.Add([pscustomobject][ordered]@{
                name = $canonicalSkill.Name
                path = [System.IO.Path]::GetRelativePath($workspace, $linkPath).Replace('\', '/')
                linkType = [string]$existing.LinkType
            })
            continue
        }
    }

    $createdLink = New-DevKitDirectoryLink -LinkPath $linkPath -TargetPath $canonicalSkill.FullName -RequireSymbolicLink:$RequireSymbolicLinks
    $linkRecords.Add([pscustomobject][ordered]@{
        name = $canonicalSkill.Name
        path = [System.IO.Path]::GetRelativePath($workspace, $linkPath).Replace('\', '/')
        linkType = [string]$createdLink.LinkType
    })
}

$codexConfig = Join-Path $workspace '.codex/config.toml'
if (-not (Test-Path -LiteralPath $codexConfig)) {
    Copy-Item -LiteralPath (Join-Path $devKitRoot '.codex/config.toml') -Destination $codexConfig
}

$sourceFiles = @()
foreach ($sourceRoot in @((Join-Path $devKitRoot '.agents/skills'), (Join-Path $devKitRoot '.codex/agents'), (Join-Path $devKitRoot '.claude/agents'))) {
    $sourceFiles += Get-ChildItem -LiteralPath $sourceRoot -File -Recurse | ForEach-Object {
        [ordered]@{
            path = [System.IO.Path]::GetRelativePath($devKitRoot, $_.FullName).Replace('\', '/')
            sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
}

$contextLines = [System.Collections.Generic.List[string]]::new()
$contextLines.Add('# 当前生效的 AI Dev Kit 上下文')
$contextLines.Add('')
$contextLines.Add("> 本文件由 Sync-DevKitAdapters.ps1 生成，不要直接编辑。")
$contextLines.Add('')
$contextLines.Add("- 框架：$($layerState.framework.name) $($layerState.framework.version)")
$contextLines.Add("- 产品 Profile：$($layerState.profile.name) $($layerState.profile.version)")
$extensionText = if ($layerState.extensions.Count -eq 0) { '无' } else { [string]::Join('、', @($layerState.extensions | ForEach-Object { "$($_.name) $($_.version)" })) }
$contextLines.Add("- 客户/项目 Extensions：$extensionText")
$contextLines.Add('')
foreach ($packLayer in $packLayers) {
    $contextLines.Add("## $($packLayer.kind)：$($packLayer.name) $($packLayer.version)")
    $contextLines.Add('')
    $rulesPath = Join-Path ([string]$packLayer.path) 'rules.md'
    if (Test-Path -LiteralPath $rulesPath -PathType Leaf) {
        $contextLines.Add((Get-Content -LiteralPath $rulesPath -Raw -Encoding utf8).Trim())
    }
    else {
        $contextLines.Add('此 Pack 没有附加规则。')
    }
    $contextLines.Add('')
}
$activeContextPath = Join-Path $workspace '.devkit/active-context.md'
Write-DevKitText -Path $activeContextPath -Content ([string]::Join([Environment]::NewLine, $contextLines) + [Environment]::NewLine)
$activeContextHash = (Get-FileHash -LiteralPath $activeContextPath -Algorithm SHA256).Hash.ToLowerInvariant()

$lock = [ordered]@{
    schemaVersion = 1
    lockedAt = [DateTimeOffset]::Now.ToString('o')
    releaseSet = $releaseSet
    stateSha256 = [string]$layerState.stateSha256
    activeContextSha256 = $activeContextHash
    framework = $layerState.framework
    profile = $layerState.profile
    extensions = @($layerState.extensions)
}
Write-DevKitJson -Path $lockPath -Value $lock

$manifest = [ordered]@{
    schemaVersion = 2
    syncedAt = [DateTimeOffset]::Now.ToString('o')
    devKitPath = $devKitRoot
    files = $sourceFiles
    claudeSkillLinks = @($linkRecords)
    managedPackSkillLinks = @($packSkillLinks)
    stateSha256 = [string]$layerState.stateSha256
}
$manifestPath = Join-Path $workspace '.devkit/adapter-manifest.json'
Write-DevKitJson -Path $manifestPath -Value $manifest

Write-Host "Dev Kit adapters synchronized to $workspace"
Write-Host "Locked release set: $releaseSet"

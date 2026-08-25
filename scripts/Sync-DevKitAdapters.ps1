[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [switch]$ReplaceClaudeSkillAdapters,
    [switch]$ReplaceManagedCopies,
    [switch]$RequireSymbolicLinks,
    [switch]$AcceptSourceChanges
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$workspace = Assert-SafeWorkspacePath $WorkspacePath
$devKitRoot = Get-DevKitRoot
if (-not (Test-Path -LiteralPath $workspace)) { New-Item -ItemType Directory -Path $workspace -Force | Out-Null }
$config = Get-DevKitConfig $workspace
$layerState = Get-DevKitLayerState -WorkspacePath $workspace -Config $config
if (-not ([System.IO.Path]::GetFullPath([string]$layerState.framework.path)).Equals($devKitRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "This synchronization script comes from '$devKitRoot', but the workspace pins '$($layerState.framework.path)'. Run the script from the pinned Dev Kit release."
}

$releaseParts = [System.Collections.Generic.List[string]]::new()
$releaseParts.Add("framework@$($layerState.framework.version)")
$releaseParts.Add("profile:$($layerState.profile.name)@$($layerState.profile.version)")
foreach ($extensionState in $layerState.extensions) { $releaseParts.Add("extension:$($extensionState.name)@$($extensionState.version)") }
$releaseSet = [string]::Join('|', $releaseParts)
$lockPath = Join-Path $workspace '.devkit/devkit.lock.json'
if (Test-Path -LiteralPath $lockPath -PathType Leaf) {
    $existingLock = Get-DevKitJsonFile -Path $lockPath -Description 'Dev Kit workspace lock'
    if ([string]$existingLock.releaseSet -eq $releaseSet -and [string]$existingLock.stateSha256 -ne [string]$layerState.stateSha256 -and -not $AcceptSourceChanges) {
        throw 'Framework or pack content changed without a version change. Review it, then re-run with -AcceptSourceChanges for intentional feature-branch development, or bump the source version.'
    }
}

$adapterRecords = [System.Collections.Generic.List[object]]::new()
trap {
    $failureMessage = $_.Exception.Message
    if ($adapterRecords.Count -gt 0) {
        $recoveryManifest = [ordered]@{
            schemaVersion = 3
            syncedAt = [DateTimeOffset]::Now.ToString('o')
            incomplete = $true
            devKitPath = $devKitRoot.Replace('\', '/')
            releaseSet = $releaseSet
            managedAdapters = @($adapterRecords)
            repositoryResources = @()
            stateSha256 = [string]$layerState.stateSha256
        }
        Write-DevKitJson -Path (Join-Path $workspace '.devkit/adapter-manifest.json') -Value $recoveryManifest
        Write-Warning 'Synchronization stopped after creating some adapters. A recovery manifest was saved; fix the reported conflict and re-run synchronization.'
    }
    throw "Dev Kit synchronization failed: $failureMessage"
}

function Get-OptionalPropertyValue {
    param([Parameter(Mandatory)]$InputObject, [Parameter(Mandatory)][string]$Name)
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

$script:adapterBackupRoot = $null
function Backup-AdapterPath {
    param([Parameter(Mandatory)][string]$Path)
    if ($null -eq $script:adapterBackupRoot) {
        $backupId = [DateTimeOffset]::Now.ToString('yyyyMMdd-HHmmss-fff')
        $script:adapterBackupRoot = Join-Path $workspace ".devkit/backups/$backupId/managed-adapters"
        New-Item -ItemType Directory -Path $script:adapterBackupRoot -Force | Out-Null
    }
    $relativePath = [System.IO.Path]::GetRelativePath($workspace, $Path)
    $backupPath = Join-Path $script:adapterBackupRoot $relativePath
    $backupParent = Split-Path -Parent $backupPath
    if (-not (Test-Path -LiteralPath $backupParent)) { New-Item -ItemType Directory -Path $backupParent -Force | Out-Null }
    Copy-Item -LiteralPath $Path -Destination $backupPath -Recurse -Force
    return $backupPath
}

function Remove-RecordedAdapter {
    param([Parameter(Mandatory)]$Adapter)
    $relativePath = [string](Get-OptionalPropertyValue -InputObject $Adapter -Name 'path')
    if ([string]::IsNullOrWhiteSpace($relativePath)) { return }
    $adapterPath = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace $relativePath)
    $item = Get-Item -LiteralPath $adapterPath -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return }
    if ($item.PSIsContainer) {
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { throw "Previously managed directory adapter is no longer a link and will not be removed: $adapterPath" }
        Remove-Item -LiteralPath $adapterPath -Force
        return
    }
    $adapterType = [string](Get-OptionalPropertyValue -InputObject $Adapter -Name 'adapterType')
    $expectedHash = [string](Get-OptionalPropertyValue -InputObject $Adapter -Name 'sha256')
    if ($adapterType -eq 'ManagedCopy' -and -not [string]::IsNullOrWhiteSpace($expectedHash)) {
        $currentHash = (Get-FileHash -LiteralPath $adapterPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($currentHash -ne $expectedHash) {
            if (-not $ReplaceManagedCopies) { throw "Managed adapter copy was edited locally and will not be overwritten: $adapterPath. Re-run with -ReplaceManagedCopies to back it up and restore the source adapter." }
            $backupPath = Backup-AdapterPath -Path $adapterPath
            Write-Warning "Backed up modified managed adapter to $backupPath"
        }
    }
    Remove-Item -LiteralPath $adapterPath -Force
}

$oldAdapterManifestPath = Join-Path $workspace '.devkit/adapter-manifest.json'
if (Test-Path -LiteralPath $oldAdapterManifestPath -PathType Leaf) {
    $oldAdapterManifest = Get-DevKitJsonFile -Path $oldAdapterManifestPath -Description 'adapter manifest'
    $managedAdapters = Get-OptionalPropertyValue -InputObject $oldAdapterManifest -Name 'managedAdapters'
    if ($null -ne $managedAdapters) {
        foreach ($adapter in @($managedAdapters)) { Remove-RecordedAdapter -Adapter $adapter }
    } else {
        foreach ($adapter in @((Get-OptionalPropertyValue -InputObject $oldAdapterManifest -Name 'managedPackSkillLinks'))) { if ($null -ne $adapter) { Remove-RecordedAdapter -Adapter $adapter } }
        foreach ($adapter in @((Get-OptionalPropertyValue -InputObject $oldAdapterManifest -Name 'claudeSkillLinks'))) { if ($null -ne $adapter) { Remove-RecordedAdapter -Adapter $adapter } }
    }
}

$canonicalSkillsRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace '.agents/skills')
$claudeSkillsRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace '.claude/skills')
$codexAgentsRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace '.codex/agents')
$claudeAgentsRoot = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace '.claude/agents')
foreach ($directory in @($canonicalSkillsRoot, $claudeSkillsRoot, $codexAgentsRoot, $claudeAgentsRoot)) {
    if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
}

function Remove-CompatibleManagedCopy {
    param(
        [Parameter(Mandatory)][string]$DestinationPath,
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][ValidateSet('Directory', 'File')][string]$Kind,
        [switch]$AllowMigration
    )
    $existing = Get-Item -LiteralPath $DestinationPath -Force -ErrorAction SilentlyContinue
    if ($null -eq $existing) { return }
    if (($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        $source = [System.IO.Path]::GetFullPath($SourcePath)
        $linkParent = Split-Path -Parent $DestinationPath
        $targetsSource = @(
            @($existing.Target) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Where-Object {
                $candidate = if ([System.IO.Path]::IsPathRooted([string]$_)) { [string]$_ } else { Join-Path $linkParent ([string]$_) }
                [System.IO.Path]::GetFullPath($candidate).Equals($source, [System.StringComparison]::OrdinalIgnoreCase)
            }
        )
        if ($targetsSource.Count -gt 0) {
            Remove-Item -LiteralPath $DestinationPath -Force
            return
        }
        if (-not $AllowMigration) { throw "AI resource name collides with an existing workspace resource: $DestinationPath" }
        throw "Unmanaged link collides with a Dev Kit resource: $DestinationPath"
    }
    if (-not $AllowMigration) { throw "AI resource name collides with an existing workspace resource: $DestinationPath" }
    $matchesSource = if ($Kind -eq 'Directory') {
        if (-not $existing.PSIsContainer) { $false } else { (Get-DevKitDirectoryFingerprint -RootPath $SourcePath) -eq (Get-DevKitDirectoryFingerprint -RootPath $DestinationPath) }
    } else {
        if ($existing.PSIsContainer) { $false } else { (Get-FileHash -LiteralPath $SourcePath -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $DestinationPath -Algorithm SHA256).Hash }
    }
    if (-not $matchesSource) {
        if (-not $ReplaceManagedCopies) { throw "Existing copied Dev Kit resource differs from its source and will not be replaced: $DestinationPath. Re-run with -ReplaceManagedCopies to back it up and migrate it to a link." }
        $backupPath = Backup-AdapterPath -Path $DestinationPath
        Write-Warning "Backed up modified copied resource to $backupPath"
    }
    if ($existing.PSIsContainer) { Remove-Item -LiteralPath $DestinationPath -Recurse -Force } else { Remove-Item -LiteralPath $DestinationPath -Force }
}

function Add-DirectoryAdapter {
    param(
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][string]$DestinationRoot,
        [Parameter(Mandatory)][string]$ResourceKind,
        [Parameter(Mandatory)][string]$Origin,
        [switch]$AllowManagedCopyMigration
    )
    $source = [System.IO.Path]::GetFullPath($SourcePath)
    $name = Split-Path $source -Leaf
    $destination = Assert-PathWithin -ParentPath $DestinationRoot -ChildPath (Join-Path $DestinationRoot $name)
    if ($source.Equals($destination, [System.StringComparison]::OrdinalIgnoreCase)) { return }
    Remove-CompatibleManagedCopy -DestinationPath $destination -SourcePath $source -Kind Directory -AllowMigration:$AllowManagedCopyMigration
    $created = New-DevKitDirectoryLink -LinkPath $destination -TargetPath $source -RequireSymbolicLink:$RequireSymbolicLinks
    $adapterRecords.Add([pscustomobject][ordered]@{
        kind = $ResourceKind; name = $name; origin = $Origin
        path = [System.IO.Path]::GetRelativePath($workspace, $destination).Replace('\', '/')
        source = $source.Replace('\', '/'); adapterType = [string]$created.LinkType
        sha256 = Get-DevKitDirectoryFingerprint -RootPath $source
    })
}

function Add-FileAdapter {
    param(
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][string]$DestinationRoot,
        [Parameter(Mandatory)][string]$ResourceKind,
        [Parameter(Mandatory)][string]$Origin,
        [switch]$AllowManagedCopyMigration
    )
    $source = [System.IO.Path]::GetFullPath($SourcePath)
    $name = Split-Path $source -Leaf
    $destination = Assert-PathWithin -ParentPath $DestinationRoot -ChildPath (Join-Path $DestinationRoot $name)
    if ($source.Equals($destination, [System.StringComparison]::OrdinalIgnoreCase)) { return }
    Remove-CompatibleManagedCopy -DestinationPath $destination -SourcePath $source -Kind File -AllowMigration:$AllowManagedCopyMigration
    $created = New-DevKitFileAdapter -LinkPath $destination -TargetPath $source -RequireSymbolicLink:$RequireSymbolicLinks
    $adapterRecords.Add([pscustomobject][ordered]@{
        kind = $ResourceKind; name = $name; origin = $Origin
        path = [System.IO.Path]::GetRelativePath($workspace, $destination).Replace('\', '/')
        source = $source.Replace('\', '/'); adapterType = [string]$created.AdapterType
        sha256 = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
    })
}

function Test-RepositoryAiResourcesEnabled {
    param([Parameter(Mandatory)]$RepositoryConfig)
    $property = $RepositoryConfig.PSObject.Properties['aiResources']
    return $null -eq $property -or $property.Value -ne $false
}

$coreSkillNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($coreSkill in Get-ChildItem -LiteralPath (Join-Path $devKitRoot '.agents/skills') -Directory) {
    $null = $coreSkillNames.Add($coreSkill.Name)
    Add-DirectoryAdapter -SourcePath $coreSkill.FullName -DestinationRoot $canonicalSkillsRoot -ResourceKind 'skill' -Origin 'core' -AllowManagedCopyMigration
}

$packSkillNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$packLayers = @($layerState.profile) + @($layerState.extensions)
foreach ($packLayer in $packLayers) {
    $packSkillsRoot = Join-Path ([string]$packLayer.path) 'skills'
    if (-not (Test-Path -LiteralPath $packSkillsRoot -PathType Container)) { continue }
    foreach ($packSkill in Get-ChildItem -LiteralPath $packSkillsRoot -Directory) {
        if ($coreSkillNames.Contains($packSkill.Name)) { throw "Pack '$($packLayer.name)' skill '$($packSkill.Name)' collides with a core Skill." }
        if (-not $packSkillNames.Add($packSkill.Name)) { throw "Duplicate Skill name across configured Profile/Extensions: $($packSkill.Name)" }
        if (-not (Test-Path -LiteralPath (Join-Path $packSkill.FullName 'SKILL.md') -PathType Leaf)) { throw "Pack Skill is missing SKILL.md: $($packSkill.FullName)" }
        Add-DirectoryAdapter -SourcePath $packSkill.FullName -DestinationRoot $canonicalSkillsRoot -ResourceKind 'skill' -Origin "$($packLayer.kind):$($packLayer.name)"
    }
}

$repositoryResourceRoots = [System.Collections.Generic.List[object]]::new()
foreach ($repository in $config.repositories.PSObject.Properties) {
    if (-not (Test-RepositoryAiResourcesEnabled -RepositoryConfig $repository.Value)) { continue }
    $repositoryPath = Resolve-DevKitPath -BasePath $workspace -Path ([string]$repository.Value.path)
    if (-not (Test-Path -LiteralPath $repositoryPath -PathType Container)) { continue }
    $repositoryResourceRoots.Add([pscustomobject][ordered]@{ Name = $repository.Name; Path = $repositoryPath })
    $repositorySkillsRoot = Join-Path $repositoryPath '.agents/skills'
    if (Test-Path -LiteralPath $repositorySkillsRoot -PathType Container) {
        foreach ($repositorySkill in Get-ChildItem -LiteralPath $repositorySkillsRoot -Directory) {
            if (-not (Test-Path -LiteralPath (Join-Path $repositorySkill.FullName 'SKILL.md') -PathType Leaf)) { throw "Repository Skill is missing SKILL.md: $($repositorySkill.FullName)" }
            Add-DirectoryAdapter -SourcePath $repositorySkill.FullName -DestinationRoot $canonicalSkillsRoot -ResourceKind 'skill' -Origin "repository:$($repository.Name)"
        }
    }
}

foreach ($canonicalSkill in Get-ChildItem -LiteralPath $canonicalSkillsRoot -Directory) {
    $linkPath = Assert-PathWithin -ParentPath $claudeSkillsRoot -ChildPath (Join-Path $claudeSkillsRoot $canonicalSkill.Name)
    $existing = Get-Item -LiteralPath $linkPath -Force -ErrorAction SilentlyContinue
    if ($null -ne $existing) {
        $isLink = ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
        if (-not $isLink -and -not $ReplaceClaudeSkillAdapters) { throw "Claude skill adapter is a copied directory: $linkPath. Re-run with -ReplaceClaudeSkillAdapters to back it up and replace it with a link." }
        if (-not $isLink) {
            $backupPath = Backup-AdapterPath -Path $linkPath
            Write-Warning "Backed up copied Claude Skill to $backupPath"
            Remove-Item -LiteralPath $linkPath -Recurse -Force
        } else { throw "Unmanaged Claude Skill link collides with canonical Skill '$($canonicalSkill.Name)': $linkPath" }
    }
    $createdLink = New-DevKitDirectoryLink -LinkPath $linkPath -TargetPath $canonicalSkill.FullName -RequireSymbolicLink:$RequireSymbolicLinks
    $adapterRecords.Add([pscustomobject][ordered]@{
        kind = 'claude-skill-adapter'; name = $canonicalSkill.Name; origin = 'workspace-canonical'
        path = [System.IO.Path]::GetRelativePath($workspace, $linkPath).Replace('\', '/')
        source = $canonicalSkill.FullName.Replace('\', '/'); adapterType = [string]$createdLink.LinkType
        sha256 = Get-DevKitDirectoryFingerprint -RootPath $canonicalSkill.FullName
    })
}

foreach ($repositoryResourceRoot in $repositoryResourceRoots) {
    $repositoryClaudeSkillsRoot = Join-Path $repositoryResourceRoot.Path '.claude/skills'
    $repositoryCanonicalSkillsRoot = Join-Path $repositoryResourceRoot.Path '.agents/skills'
    if (Test-Path -LiteralPath $repositoryClaudeSkillsRoot -PathType Container) {
        foreach ($repositoryClaudeSkill in Get-ChildItem -LiteralPath $repositoryClaudeSkillsRoot -Directory) {
            if (Test-Path -LiteralPath (Join-Path $repositoryCanonicalSkillsRoot $repositoryClaudeSkill.Name)) { continue }
            if (-not (Test-Path -LiteralPath (Join-Path $repositoryClaudeSkill.FullName 'SKILL.md') -PathType Leaf)) { throw "Repository Claude Skill is missing SKILL.md: $($repositoryClaudeSkill.FullName)" }
            Add-DirectoryAdapter -SourcePath $repositoryClaudeSkill.FullName -DestinationRoot $claudeSkillsRoot -ResourceKind 'claude-only-skill' -Origin "repository:$($repositoryResourceRoot.Name)"
        }
    }
}

foreach ($agent in Get-ChildItem -LiteralPath (Join-Path $devKitRoot '.codex/agents') -Filter '*.toml' -File) { Add-FileAdapter -SourcePath $agent.FullName -DestinationRoot $codexAgentsRoot -ResourceKind 'codex-agent' -Origin 'core' -AllowManagedCopyMigration }
foreach ($agent in Get-ChildItem -LiteralPath (Join-Path $devKitRoot '.claude/agents') -Filter '*.md' -File) { Add-FileAdapter -SourcePath $agent.FullName -DestinationRoot $claudeAgentsRoot -ResourceKind 'claude-agent' -Origin 'core' -AllowManagedCopyMigration }
foreach ($repositoryResourceRoot in $repositoryResourceRoots) {
    $repositoryCodexAgentsRoot = Join-Path $repositoryResourceRoot.Path '.codex/agents'
    if (Test-Path -LiteralPath $repositoryCodexAgentsRoot -PathType Container) {
        foreach ($agent in Get-ChildItem -LiteralPath $repositoryCodexAgentsRoot -Filter '*.toml' -File) { Add-FileAdapter -SourcePath $agent.FullName -DestinationRoot $codexAgentsRoot -ResourceKind 'codex-agent' -Origin "repository:$($repositoryResourceRoot.Name)" }
    }
    $repositoryClaudeAgentsRoot = Join-Path $repositoryResourceRoot.Path '.claude/agents'
    if (Test-Path -LiteralPath $repositoryClaudeAgentsRoot -PathType Container) {
        foreach ($agent in Get-ChildItem -LiteralPath $repositoryClaudeAgentsRoot -Filter '*.md' -File) { Add-FileAdapter -SourcePath $agent.FullName -DestinationRoot $claudeAgentsRoot -ResourceKind 'claude-agent' -Origin "repository:$($repositoryResourceRoot.Name)" }
    }
}

function Assert-UniqueSkillIdentities {
    param([Parameter(Mandatory)][string]$SkillsRoot, [Parameter(Mandatory)][string]$ToolName)
    $identities = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($skill in Get-ChildItem -LiteralPath $SkillsRoot -Directory) {
        $skillFile = Join-Path $skill.FullName 'SKILL.md'
        if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) { continue }
        $match = [regex]::Match((Get-Content -LiteralPath $skillFile -Raw), '(?m)^name:\s*[''\"]?([^''\"\r\n]+)')
        $identity = if ($match.Success) { $match.Groups[1].Value.Trim() } else { $skill.Name }
        if ($identities.ContainsKey($identity)) { throw "$ToolName Skill identity '$identity' is duplicated by '$($identities[$identity])' and '$($skill.FullName)'. Rename one repository resource." }
        $identities[$identity] = $skill.FullName
    }
}

function Assert-UniqueAgentIdentities {
    param([Parameter(Mandatory)][string]$AgentsRoot, [Parameter(Mandatory)][string]$Filter, [Parameter(Mandatory)][string]$Pattern, [Parameter(Mandatory)][string]$ToolName)
    $identities = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($agent in Get-ChildItem -LiteralPath $AgentsRoot -Filter $Filter -File) {
        $match = [regex]::Match((Get-Content -LiteralPath $agent.FullName -Raw), $Pattern)
        $identity = if ($match.Success) { $match.Groups[1].Value.Trim() } else { [System.IO.Path]::GetFileNameWithoutExtension($agent.Name) }
        if ($identities.ContainsKey($identity)) { throw "$ToolName Agent identity '$identity' is duplicated by '$($identities[$identity])' and '$($agent.FullName)'. Rename one repository Agent." }
        $identities[$identity] = $agent.FullName
    }
}

Assert-UniqueSkillIdentities -SkillsRoot $canonicalSkillsRoot -ToolName 'Codex'
Assert-UniqueSkillIdentities -SkillsRoot $claudeSkillsRoot -ToolName 'Claude'
Assert-UniqueAgentIdentities -AgentsRoot $codexAgentsRoot -Filter '*.toml' -Pattern '(?m)^name\s*=\s*["'']([^"'']+)' -ToolName 'Codex'
Assert-UniqueAgentIdentities -AgentsRoot $claudeAgentsRoot -Filter '*.md' -Pattern '(?m)^name:\s*["'']?([^"''\r\n]+)' -ToolName 'Claude'

$codexConfig = Join-Path $workspace '.codex/config.toml'
if (-not (Test-Path -LiteralPath $codexConfig)) { Copy-Item -LiteralPath (Join-Path $devKitRoot '.codex/config.toml') -Destination $codexConfig }

$contextLines = [System.Collections.Generic.List[string]]::new()
$contextLines.Add('# 当前生效的 AI Dev Kit 上下文')
$contextLines.Add('')
$contextLines.Add('> 本文件由 Sync-DevKitAdapters.ps1 生成，不要直接编辑。')
$contextLines.Add('')
$contextLines.Add("- 框架：$($layerState.framework.name) $($layerState.framework.version)")
$contextLines.Add("- 产品 Profile：$($layerState.profile.name) $($layerState.profile.version)")
$extensionText = if ($layerState.extensions.Count -eq 0) { '无' } else { [string]::Join('、', @($layerState.extensions | ForEach-Object { "$($_.name) $($_.version)" })) }
$contextLines.Add("- 客户/项目 Extensions：$extensionText")
$repositoryResourceText = if ($repositoryResourceRoots.Count -eq 0) { '无' } else { [string]::Join('、', @($repositoryResourceRoots | ForEach-Object { $_.Name })) }
$contextLines.Add("- 已汇聚子仓库 AI 资源：$repositoryResourceText")
$contextLines.Add('')
foreach ($packLayer in $packLayers) {
    $contextLines.Add("## $($packLayer.kind)：$($packLayer.name) $($packLayer.version)")
    $contextLines.Add('')
    $rulesPath = Join-Path ([string]$packLayer.path) 'rules.md'
    if (Test-Path -LiteralPath $rulesPath -PathType Leaf) { $contextLines.Add((Get-Content -LiteralPath $rulesPath -Raw -Encoding utf8).Trim()) } else { $contextLines.Add('此 Pack 没有附加规则。') }
    $contextLines.Add('')
}
$activeContextPath = Join-Path $workspace '.devkit/active-context.md'
Write-DevKitText -Path $activeContextPath -Content ([string]::Join([Environment]::NewLine, $contextLines) + [Environment]::NewLine)
$activeContextHash = (Get-FileHash -LiteralPath $activeContextPath -Algorithm SHA256).Hash.ToLowerInvariant()

$lock = [ordered]@{
    schemaVersion = 1; lockedAt = [DateTimeOffset]::Now.ToString('o'); releaseSet = $releaseSet
    stateSha256 = [string]$layerState.stateSha256; activeContextSha256 = $activeContextHash
    framework = $layerState.framework; profile = $layerState.profile; extensions = @($layerState.extensions)
}
Write-DevKitJson -Path $lockPath -Value $lock

$manifest = [ordered]@{
    schemaVersion = 3; syncedAt = [DateTimeOffset]::Now.ToString('o')
    devKitPath = $devKitRoot.Replace('\', '/'); releaseSet = $releaseSet
    managedAdapters = @($adapterRecords)
    repositoryResources = @($repositoryResourceRoots | ForEach-Object { [ordered]@{ name = $_.Name; path = $_.Path.Replace('\', '/') } })
    stateSha256 = [string]$layerState.stateSha256
}
Write-DevKitJson -Path (Join-Path $workspace '.devkit/adapter-manifest.json') -Value $manifest

Write-Host "Dev Kit thin adapters synchronized to $workspace"
Write-Host "Locked release set: $releaseSet"
Write-Host "Linked repository AI resources: $repositoryResourceText"
if ($null -ne $script:adapterBackupRoot) { Write-Host "Adapter backups: $script:adapterBackupRoot" }
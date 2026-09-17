Set-StrictMode -Version Latest

function Get-DevKitRoot {
    return [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}

function Resolve-DevKitPath {
    param(
        [Parameter(Mandatory)][string]$BasePath,
        [Parameter(Mandatory)][string]$Path
    )

    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $BasePath $Path))
}

function Assert-SafeWorkspacePath {
    param([Parameter(Mandatory)][string]$WorkspacePath)

    $resolved = [System.IO.Path]::GetFullPath($WorkspacePath)
    $root = [System.IO.Path]::GetPathRoot($resolved)
    if ([string]::IsNullOrWhiteSpace($resolved) -or $resolved -eq $root) {
        throw "WorkspacePath must be a concrete directory below a filesystem root: $resolved"
    }

    return $resolved
}

function Assert-PathWithin {
    param(
        [Parameter(Mandatory)][string]$ParentPath,
        [Parameter(Mandatory)][string]$ChildPath
    )

    $parent = [System.IO.Path]::GetFullPath($ParentPath).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $child = [System.IO.Path]::GetFullPath($ChildPath)
    $prefix = $parent + [System.IO.Path]::DirectorySeparatorChar
    if (-not $child.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to operate outside workspace. Parent: $parent; child: $child"
    }

    return $child
}

function Write-DevKitText {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Content
    )

    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

function Expand-DevKitTemplate {
    param(
        [Parameter(Mandatory)][string]$TemplatePath,
        [Parameter(Mandatory)][string]$DestinationPath,
        [Parameter(Mandatory)][hashtable]$Tokens
    )

    $content = [System.IO.File]::ReadAllText($TemplatePath)
    foreach ($token in $Tokens.GetEnumerator()) {
        $placeholder = '{{' + [string]$token.Key + '}}'
        $content = $content.Replace($placeholder, [string]$token.Value)
    }
    Write-DevKitText -Path $DestinationPath -Content $content
}

function Copy-DevKitDirectoryContents {
    param(
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][string]$DestinationPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
        throw "Managed source directory does not exist: $SourcePath"
    }
    if (-not (Test-Path -LiteralPath $DestinationPath)) {
        New-Item -ItemType Directory -Path $DestinationPath -Force | Out-Null
    }
    Get-ChildItem -LiteralPath $SourcePath -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $DestinationPath -Recurse -Force
    }
}

function New-DevKitDirectoryLink {
    param(
        [Parameter(Mandatory)][string]$LinkPath,
        [Parameter(Mandatory)][string]$TargetPath,
        [switch]$RequireSymbolicLink
    )

    $resolvedTarget = [System.IO.Path]::GetFullPath($TargetPath)
    if (-not (Test-Path -LiteralPath $resolvedTarget -PathType Container)) {
        throw "Directory-link target does not exist: $resolvedTarget"
    }
    if (Test-Path -LiteralPath $LinkPath) {
        throw "Directory-link path already exists: $LinkPath"
    }

    $linkParent = Split-Path -Parent $LinkPath
    if (-not (Test-Path -LiteralPath $linkParent)) {
        New-Item -ItemType Directory -Path $linkParent -Force | Out-Null
    }
    $relativeTarget = [System.IO.Path]::GetRelativePath($linkParent, $resolvedTarget)

    try {
        return New-Item -ItemType SymbolicLink -Path $LinkPath -Target $relativeTarget -ErrorAction Stop
    }
    catch {
        if ($RequireSymbolicLink) {
            throw "Unable to create symbolic link '$LinkPath'. Enable Windows Developer Mode or run with symlink privileges. $($_.Exception.Message)"
        }

        $isWindowsPlatform = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform(
            [System.Runtime.InteropServices.OSPlatform]::Windows
        )
        if (-not $isWindowsPlatform) {
            throw
        }

        Write-Warning "Symbolic-link creation is unavailable; using an NTFS directory junction for $LinkPath."
        return New-Item -ItemType Junction -Path $LinkPath -Target $resolvedTarget -ErrorAction Stop
    }
}

function New-DevKitFileAdapter {
    param(
        [Parameter(Mandatory)][string]$LinkPath,
        [Parameter(Mandatory)][string]$TargetPath,
        [switch]$RequireSymbolicLink
    )

    $resolvedTarget = [System.IO.Path]::GetFullPath($TargetPath)
    if (-not (Test-Path -LiteralPath $resolvedTarget -PathType Leaf)) {
        throw "File-adapter target does not exist: $resolvedTarget"
    }
    if (Test-Path -LiteralPath $LinkPath) {
        throw "File-adapter path already exists: $LinkPath"
    }

    $linkParent = Split-Path -Parent $LinkPath
    if (-not (Test-Path -LiteralPath $linkParent)) {
        New-Item -ItemType Directory -Path $linkParent -Force | Out-Null
    }
    $relativeTarget = [System.IO.Path]::GetRelativePath($linkParent, $resolvedTarget)

    try {
        $item = New-Item -ItemType SymbolicLink -Path $LinkPath -Target $relativeTarget -ErrorAction Stop
        return [pscustomobject][ordered]@{ Item = $item; AdapterType = 'SymbolicLink' }
    }
    catch {
        if ($RequireSymbolicLink) {
            throw "Unable to create symbolic link '$LinkPath'. Enable Windows Developer Mode or run with symlink privileges. $($_.Exception.Message)"
        }
    }

    $targetRoot = [System.IO.Path]::GetPathRoot($resolvedTarget)
    $linkRoot = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($LinkPath))
    if ($targetRoot.Equals($linkRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        try {
            $item = New-Item -ItemType HardLink -Path $LinkPath -Target $resolvedTarget -ErrorAction Stop
            Write-Warning "Symbolic-link creation is unavailable; using a hard link for $LinkPath."
            return [pscustomobject][ordered]@{ Item = $item; AdapterType = 'HardLink' }
        }
        catch {
            # Fall through to the managed-copy compatibility path below.
        }
    }

    Copy-Item -LiteralPath $resolvedTarget -Destination $LinkPath -Force
    Write-Warning "Symbolic-link and hard-link creation are unavailable; using a managed adapter copy for $LinkPath. Enable Windows Developer Mode and re-sync with -RequireSymbolicLinks for a zero-copy workspace."
    return [pscustomobject][ordered]@{
        Item = Get-Item -LiteralPath $LinkPath -Force
        AdapterType = 'ManagedCopy'
    }
}

function Get-DevKitConfig {
    param([Parameter(Mandatory)][string]$WorkspacePath)

    $workspace = Assert-SafeWorkspacePath $WorkspacePath
    $configPath = Join-Path $workspace '.devkit/devkit.config.json'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        throw "Dev Kit config not found: $configPath"
    }

    try {
        return Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    }
    catch {
        throw "Invalid Dev Kit config at $configPath. $($_.Exception.Message)"
    }
}

function Get-DevKitJsonFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Description
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "$Description not found: $Path"
    }
    try {
        return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    }
    catch {
        throw "Invalid $Description at $Path. $($_.Exception.Message)"
    }
}

function Get-DevKitDirectoryFingerprint {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [string[]]$RelativePaths = @('.')
    )

    $root = [System.IO.Path]::GetFullPath($RootPath)
    $records = [System.Collections.Generic.List[string]]::new()
    foreach ($relativePath in $RelativePaths) {
        $candidate = Resolve-DevKitPath -BasePath $root -Path $relativePath
        if (-not (Test-Path -LiteralPath $candidate)) { continue }

        $item = Get-Item -LiteralPath $candidate -Force
        $files = if ($item.PSIsContainer) {
            Get-ChildItem -LiteralPath $candidate -File -Recurse -Force |
                Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.FullName -notmatch '[\\/]\.devkit[\\/]' }
        }
        else {
            @($item)
        }
        foreach ($file in $files) {
            $relativeFile = [System.IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
            $fileHash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            $records.Add("${relativeFile}:$fileHash")
        }
    }

    $payload = [string]::Join("`n", @($records | Sort-Object -Unique))
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    return [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function Get-DevKitLayerState {
    param(
        [Parameter(Mandatory)][string]$WorkspacePath,
        [Parameter(Mandatory)]$Config
    )

    if ([int]$Config.schemaVersion -ne 2) {
        throw "Unsupported config schemaVersion: $($Config.schemaVersion). Expected 2."
    }
    if ($null -eq $Config.framework) {
        throw 'Config is missing framework settings.'
    }

    $workspace = Assert-SafeWorkspacePath $WorkspacePath
    $devKitPath = Resolve-DevKitPath -BasePath $workspace -Path ([string]$Config.devKitPath)
    $frameworkManifest = Get-DevKitJsonFile -Path (Join-Path $devKitPath 'devkit.manifest.json') -Description 'Dev Kit manifest'
    if ([string]$frameworkManifest.name -ne 'ai-dev-kit') {
        throw "Unexpected Dev Kit name: $($frameworkManifest.name)"
    }
    if ([string]$frameworkManifest.version -ne [string]$Config.framework.version) {
        throw "Configured Dev Kit version '$($Config.framework.version)' does not match source version '$($frameworkManifest.version)'. Update the pinned version intentionally before synchronization."
    }

    $frameworkHash = Get-DevKitDirectoryFingerprint -RootPath $devKitPath -RelativePaths @(
        'devkit.manifest.json', '.agents/skills', '.codex/agents', '.claude/agents',
        'scripts', 'templates', 'profiles', 'policies'
    )
    $frameworkState = [ordered]@{
        name = [string]$frameworkManifest.name
        version = [string]$frameworkManifest.version
        path = $devKitPath.Replace('\', '/')
        contentSha256 = $frameworkHash
    }

    function Resolve-PackState {
        param(
            [Parameter(Mandatory)]$PackConfig,
            [Parameter(Mandatory)][ValidateSet('profile', 'extension')][string]$ExpectedKind
        )

        $packPath = Resolve-DevKitPath -BasePath $workspace -Path ([string]$PackConfig.path)
        $packManifest = Get-DevKitJsonFile -Path (Join-Path $packPath 'devkit-pack.json') -Description 'Dev Kit pack manifest'
        if ([string]$packManifest.kind -ne $ExpectedKind) {
            throw "Pack '$($packManifest.name)' has kind '$($packManifest.kind)', expected '$ExpectedKind'."
        }
        if ([string]$packManifest.name -ne [string]$PackConfig.name) {
            throw "Configured pack name '$($PackConfig.name)' does not match source name '$($packManifest.name)'."
        }
        if ([string]$packManifest.version -ne [string]$PackConfig.version) {
            throw "Configured pack '$($PackConfig.name)' version '$($PackConfig.version)' does not match source version '$($packManifest.version)'."
        }
        return [ordered]@{
            kind = $ExpectedKind
            name = [string]$packManifest.name
            version = [string]$packManifest.version
            path = $packPath.Replace('\', '/')
            contentSha256 = Get-DevKitDirectoryFingerprint -RootPath $packPath
        }
    }

    if ($null -eq $Config.framework.profile) {
        throw 'Config must select exactly one product profile.'
    }
    $profileState = Resolve-PackState -PackConfig $Config.framework.profile -ExpectedKind 'profile'
    $extensionStates = [System.Collections.Generic.List[object]]::new()
    $extensionNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($extension in @($Config.framework.extensions)) {
        if (-not $extensionNames.Add([string]$extension.name)) {
            throw "Duplicate extension name: $($extension.name)"
        }
        $extensionStates.Add((Resolve-PackState -PackConfig $extension -ExpectedKind 'extension'))
    }

    $stateLines = [System.Collections.Generic.List[string]]::new()
    $stateLines.Add("framework:$($frameworkState.name):$($frameworkState.version):$($frameworkState.contentSha256)")
    $stateLines.Add("profile:$($profileState.name):$($profileState.version):$($profileState.contentSha256)")
    foreach ($extensionState in $extensionStates) {
        $stateLines.Add("extension:$($extensionState.name):$($extensionState.version):$($extensionState.contentSha256)")
    }
    $stateBytes = [System.Text.Encoding]::UTF8.GetBytes([string]::Join("`n", $stateLines))
    $stateHash = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($stateBytes)).ToLowerInvariant()

    return [pscustomobject][ordered]@{
        framework = [pscustomobject]$frameworkState
        profile = [pscustomobject]$profileState
        extensions = @($extensionStates)
        stateSha256 = $stateHash
    }
}

function Assert-DevKitWorkspaceLock {
    param(
        [Parameter(Mandatory)][string]$WorkspacePath,
        [Parameter(Mandatory)]$Config
    )

    $workspace = Assert-SafeWorkspacePath $WorkspacePath
    $lockPath = Join-Path $workspace '.devkit/devkit.lock.json'
    $lock = Get-DevKitJsonFile -Path $lockPath -Description 'Dev Kit workspace lock'
    $state = Get-DevKitLayerState -WorkspacePath $workspace -Config $Config
    if ([string]$lock.stateSha256 -ne [string]$state.stateSha256) {
        throw 'Dev Kit source, Profile, or Extension differs from devkit.lock.json. Review the change and run Sync-DevKitAdapters.ps1 before starting work.'
    }
    $activeContextPath = Join-Path $workspace '.devkit/active-context.md'
    if (-not (Test-Path -LiteralPath $activeContextPath -PathType Leaf)) {
        throw "Active framework context not found: $activeContextPath"
    }
    $activeContextHash = (Get-FileHash -LiteralPath $activeContextPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ([string]$lock.activeContextSha256 -ne $activeContextHash) {
        throw 'Active framework context differs from devkit.lock.json. Run Sync-DevKitAdapters.ps1.'
    }
    return [pscustomobject][ordered]@{ Lock = $lock; State = $state }
}

function Get-DevKitRepositoryPath {
    param(
        [Parameter(Mandatory)][string]$WorkspacePath,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][string]$RepositoryName
    )

    $property = $Config.repositories.PSObject.Properties[$RepositoryName]
    if ($null -eq $property) {
        throw "Repository '$RepositoryName' is not configured."
    }
    return Resolve-DevKitPath -BasePath $WorkspacePath -Path ([string]$property.Value.path)
}

function Assert-DevKitTaskId {
    param([Parameter(Mandatory)][string]$TaskId)

    if ($TaskId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$' -or $TaskId.Contains('..')) {
        throw "TaskId must be 2-64 safe characters: letters, digits, dot, underscore, or hyphen."
    }
}

function Get-DevKitTaskManifest {
    param([Parameter(Mandatory)][string]$TaskPath)

    $manifestPath = Join-Path $TaskPath 'task.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw "Task manifest not found: $manifestPath"
    }
    try {
        return Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    }
    catch {
        throw "Invalid task manifest at $manifestPath. $($_.Exception.Message)"
    }
}

function Get-DevKitTaskWorkflow {
    param([Parameter(Mandatory)]$Task)
    $property = $Task.PSObject.Properties['workflow']
    if ($null -eq $property) { return 'staged' }
    if ([string]$property.Value -notin @('plan-first', 'staged')) {
        throw "Unsupported task workflow: $($property.Value)"
    }
    return [string]$property.Value
}

function Write-DevKitJson {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$Value
    )
    $json = $Value | ConvertTo-Json -Depth 20
    Write-DevKitText -Path $Path -Content ($json + [Environment]::NewLine)
}

function Get-LatestDevKitQualitySummary {
    param([Parameter(Mandatory)][string]$TaskPath)

    $evidenceRoot = Join-Path $TaskPath 'evidence/quality-gates'
    if (-not (Test-Path -LiteralPath $evidenceRoot -PathType Container)) {
        return $null
    }
    $latest = Get-ChildItem -LiteralPath $evidenceRoot -Filter 'quality-summary.json' -File -Recurse |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First 1
    if ($null -eq $latest) {
        return $null
    }
    return Get-Content -LiteralPath $latest.FullName -Raw | ConvertFrom-Json
}

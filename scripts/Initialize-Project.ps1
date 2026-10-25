#requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$ProjectPath,
    [ValidateSet('Both', 'Codex', 'Claude')][string]$Tool = 'Both'
)

$ErrorActionPreference = 'Stop'
$kitRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$project = Get-Item -LiteralPath $ProjectPath -Force
if (-not $project.PSIsContainer -or $project.PSProvider.Name -ne 'FileSystem') {
    throw 'ProjectPath must be an existing filesystem directory.'
}
$projectRoot = $project.FullName
$comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
$separator = [IO.Path]::DirectorySeparatorChar
$kitPrefix = $kitRoot.TrimEnd($separator) + $separator
$projectPrefix = $projectRoot.TrimEnd($separator) + $separator
if ($projectRoot.Equals($kitRoot, $comparison) -or $projectPrefix.StartsWith($kitPrefix, $comparison) -or $kitPrefix.StartsWith($projectPrefix, $comparison)) {
    throw 'Choose a project directory separate from the Kit checkout.'
}

function Assert-PlainDirectoryPath([string]$Path) {
    $cursor = $Path
    while ($cursor) {
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if ($item -and (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
            throw "Directory path is a file or link; inspect it before installation: $cursor"
        }
        $cursor = Split-Path -Parent $cursor
    }
}
Assert-PlainDirectoryPath $projectRoot

$copies = [Collections.Generic.List[object]]::new()
$skillRoot = Join-Path $kitRoot '.agents/skills'
$skillDirectories = @(Get-ChildItem -LiteralPath $skillRoot -Directory -Filter 'aidev-*')
foreach ($file in ($skillDirectories | Get-ChildItem -File -Recurse -Force)) {
    $relative = [IO.Path]::GetRelativePath($skillRoot, $file.FullName)
    $copies.Add(@{ Source = $file.FullName; Target = Join-Path $projectRoot ".agents/skills/$relative" })
}
$copies.Add(@{ Source = Join-Path $kitRoot 'templates/AGENTS.md'; Target = Join-Path $projectRoot 'AGENTS.md' })
$copies.Add(@{ Source = Join-Path $kitRoot 'templates/AGENTS.local.example.md'; Target = Join-Path $projectRoot 'AGENTS.local.example.md' })
if ($Tool -ne 'Codex') {
    $copies.Add(@{ Source = Join-Path $kitRoot 'templates/CLAUDE.md'; Target = Join-Path $projectRoot 'CLAUDE.md' })
}

$pending = [Collections.Generic.List[object]]::new()
$conflicts = [Collections.Generic.List[string]]::new()
foreach ($copy in $copies) {
    Assert-PlainDirectoryPath (Split-Path -Parent $copy.Target)
    $existing = Get-Item -LiteralPath $copy.Target -Force -ErrorAction SilentlyContinue
    if (-not $existing) { $pending.Add($copy); continue }
    if ($existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        $conflicts.Add($copy.Target)
    }
    elseif ((Get-FileHash -LiteralPath $copy.Source).Hash -ne (Get-FileHash -LiteralPath $copy.Target).Hash) {
        $conflicts.Add($copy.Target)
    }
}

$adaptersToCreate = [Collections.Generic.List[object]]::new()
if ($Tool -ne 'Codex') {
    Assert-PlainDirectoryPath (Join-Path $projectRoot '.claude/skills')
    foreach ($skill in $skillDirectories) {
        $claudePath = Join-Path $projectRoot ".claude/skills/$($skill.Name)"
        $canonicalPath = Join-Path $projectRoot ".agents/skills/$($skill.Name)"
        $adapter = Get-Item -LiteralPath $claudePath -Force -ErrorAction SilentlyContinue
        if (-not $adapter) {
            $adaptersToCreate.Add(@{ Path = $claudePath; Target = $canonicalPath })
        }
        elseif (-not ($adapter.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not $adapter.PSIsContainer) {
            $conflicts.Add($claudePath)
        }
        else {
            $resolved = $adapter.ResolveLinkTarget($true)
            if (-not $resolved -or -not $resolved.FullName.Equals($canonicalPath, $comparison)) {
                $conflicts.Add($claudePath)
            }
        }
    }
}
if ($conflicts.Count) {
    throw ("Installation stopped without writing. Compare and merge existing files first:" + [Environment]::NewLine + ($conflicts -join [Environment]::NewLine))
}

if ($PSCmdlet.ShouldProcess($projectRoot, "Install $($pending.Count) new files and $Tool skill entry points")) {
    foreach ($copy in $pending) {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $copy.Target) -Force
        # CreateNew refuses an overwrite even if a file appeared after preflight.
        $stream = [IO.File]::Open($copy.Target, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            $bytes = [IO.File]::ReadAllBytes($copy.Source)
            $stream.Write($bytes, 0, $bytes.Length)
        }
        finally { $stream.Dispose() }
    }
    foreach ($adapter in $adaptersToCreate) {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $adapter.Path) -Force
        $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
        $null = New-Item -ItemType $linkType -Path $adapter.Path -Target $adapter.Target
    }
    Write-Host "Installed $($pending.Count) new files in $projectRoot. Existing identical files were reused."
    Write-Host 'Start with aidev-deliver-new-project; product documents are created only when needed.'
}

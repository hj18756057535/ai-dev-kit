[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [string]$RequirementsPath = 'requirements',
    [string]$BackendPath = 'backend',
    [string]$FrontendPath = 'frontend',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$workspace = Assert-SafeWorkspacePath $WorkspacePath
$devKitRoot = Get-DevKitRoot
if (-not (Test-Path -LiteralPath $workspace)) {
    New-Item -ItemType Directory -Path $workspace -Force | Out-Null
}
New-Item -ItemType Directory -Path (Join-Path $workspace '.devkit') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $workspace '.agent-work') -Force | Out-Null

$relativeDevKitPath = [System.IO.Path]::GetRelativePath($workspace, $devKitRoot).Replace('\', '/')
$frameworkManifest = Get-DevKitJsonFile -Path (Join-Path $devKitRoot 'devkit.manifest.json') -Description 'Dev Kit manifest'
$profilePath = Join-Path $devKitRoot 'profiles/base'
$profileManifest = Get-DevKitJsonFile -Path (Join-Path $profilePath 'devkit-pack.json') -Description 'base Profile manifest'
$relativeProfilePath = [System.IO.Path]::GetRelativePath($workspace, $profilePath).Replace('\', '/')
$tokens = @{
    WORKSPACE_NAME = Split-Path $workspace -Leaf
    DEVKIT_PATH = $relativeDevKitPath
    REQUIREMENTS_PATH = $RequirementsPath.Replace('\', '/')
    BACKEND_PATH = $BackendPath.Replace('\', '/')
    FRONTEND_PATH = $FrontendPath.Replace('\', '/')
    DEVKIT_VERSION = [string]$frameworkManifest.version
    PROFILE_NAME = [string]$profileManifest.name
    PROFILE_VERSION = [string]$profileManifest.version
    PROFILE_PATH = $relativeProfilePath
}

$files = @(
    @{ Template = (Join-Path $devKitRoot 'templates/workspace/devkit.config.json'); Destination = (Join-Path $workspace '.devkit/devkit.config.json') },
    @{ Template = (Join-Path $devKitRoot 'templates/workspace/AGENTS.md'); Destination = (Join-Path $workspace 'AGENTS.md') },
    @{ Template = (Join-Path $devKitRoot 'templates/workspace/CLAUDE.md'); Destination = (Join-Path $workspace 'CLAUDE.md') },
    @{ Template = (Join-Path $devKitRoot 'templates/workspace/AGENTS.local.example.md'); Destination = (Join-Path $workspace 'AGENTS.local.example.md') }
)

foreach ($file in $files) {
    if ((Test-Path -LiteralPath $file.Destination) -and -not $Force) {
        Write-Warning "Keeping existing file: $($file.Destination)"
        continue
    }
    Expand-DevKitTemplate -TemplatePath $file.Template -DestinationPath $file.Destination -Tokens $tokens
}

& (Join-Path $PSScriptRoot 'Sync-DevKitAdapters.ps1') -WorkspacePath $workspace

Write-Host "工作区初始化完成：$workspace"
Write-Host '下一步：'
Write-Host '  1. 编辑 .devkit/devkit.config.json，确认发布版路径、框架版本、Profile/Extension、仓库路径、aiResources 和质量门。'
Write-Host '  2. 复制 AGENTS.local.example.md 为 AGENTS.local.md，填写本机 JDK、Maven、Python 和共享规则路径。'
Write-Host '  3. 从工作区根启动 AI；根发现目录已经链接 Core 与启用子仓库的 Skill/Agent。'
Write-Host '  4. 运行 Test-DevWorkspace.ps1 检查工作区。'

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PackPath,
    [Parameter(Mandatory)][ValidateSet('profile', 'extension')][string]$Kind,
    [Parameter(Mandatory)][string]$Name,
    [string]$Version = '0.1.0'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

if ($Name -notmatch '^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$') {
    throw 'Pack Name must be 3-64 lowercase letters, digits, or hyphens, and cannot start or end with a hyphen.'
}
if ($Version -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$') {
    throw 'Pack Version must use semantic version form such as 1.2.0 or 1.2.0-beta.1.'
}

$resolvedPackPath = [System.IO.Path]::GetFullPath($PackPath)
$root = [System.IO.Path]::GetPathRoot($resolvedPackPath)
if ($resolvedPackPath -eq $root) {
    throw "PackPath must be below a filesystem root: $resolvedPackPath"
}
$manifestPath = Join-Path $resolvedPackPath 'devkit-pack.json'
if (Test-Path -LiteralPath $manifestPath) {
    throw "Pack already exists and will not be overwritten: $manifestPath"
}

foreach ($directory in @($resolvedPackPath, (Join-Path $resolvedPackPath 'skills'))) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}
$manifest = [ordered]@{
    schemaVersion = 1
    kind = $Kind
    name = $Name
    version = $Version
}
Write-DevKitJson -Path $manifestPath -Value $manifest

$kindLabel = if ($Kind -eq 'profile') { '产品 Profile' } else { '客户/项目 Extension' }
$rules = @"
# $Name $kindLabel

## 适用范围

<!-- 说明适用的标准产品、客户或交付边界。 -->

## 工程与业务约定

<!-- 只记录本层特有规则；不要复制 AI Dev Kit 核心流程。 -->

## 不得进入核心框架的差异

<!-- 客户字段、专属接口、部署地址、私有流程等。禁止写入密码、Token 或生产数据。 -->

## 可回馈核心的候选能力

<!-- 至少跨两个项目验证后，再通过 Dev Kit feature 分支提炼。 -->
"@
Write-DevKitText -Path (Join-Path $resolvedPackPath 'rules.md') -Content ($rules.TrimStart() + [Environment]::NewLine)

Write-Host "$kindLabel 已创建：$resolvedPackPath"
Write-Host '在 skills/<skill-name>/SKILL.md 中增加本层 Skill，然后把此 Pack 配置到工作区并运行 Sync-DevKitAdapters.ps1。'

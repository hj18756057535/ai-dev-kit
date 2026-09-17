[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorkspacePath,
    [Parameter(Mandatory)][string]$TaskId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

Assert-DevKitTaskId $TaskId
$workspace = Assert-SafeWorkspacePath $WorkspacePath
$config = Get-DevKitConfig $workspace
$taskPath = Assert-PathWithin -ParentPath $workspace -ChildPath (Join-Path $workspace ".agent-work/$TaskId")
$task = Get-DevKitTaskManifest $taskPath

$runId = [DateTimeOffset]::Now.ToString('yyyyMMdd-HHmmss-fff')
$runPath = Join-Path $taskPath "evidence/quality-gates/$runId"
New-Item -ItemType Directory -Path $runPath -Force | Out-Null
$results = [System.Collections.Generic.List[object]]::new()
$enabledGates = @($config.qualityGates | Where-Object { $_.enabled -eq $true })

foreach ($gate in $enabledGates) {
    $gateName = [string]$gate.name
    if ($gateName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$') {
        throw "Unsafe quality gate name: $gateName"
    }
    $required = $gate.required -eq $true
    $started = [DateTimeOffset]::Now
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $status = 'failed'
    $exitCode = $null
    $message = ''
    $repoPath = ''
    $logPath = Join-Path $runPath "$gateName.log"

    try {
        $repoPath = Get-DevKitRepositoryPath -WorkspacePath $workspace -Config $config -RepositoryName ([string]$gate.repository)
        if (-not (Test-Path -LiteralPath $repoPath -PathType Container)) {
            throw "Repository directory does not exist: $repoPath"
        }

        $configuredExecutable = [string]$gate.executable
        $isPath = [System.IO.Path]::IsPathRooted($configuredExecutable) -or $configuredExecutable.StartsWith('.') -or $configuredExecutable.Contains('/') -or $configuredExecutable.Contains('\')
        if ($isPath) {
            $resolvedExecutable = Resolve-DevKitPath -BasePath $repoPath -Path $configuredExecutable
            if (-not (Test-Path -LiteralPath $resolvedExecutable -PathType Leaf)) {
                throw "Executable not found: $resolvedExecutable"
            }
        }
        else {
            $command = Get-Command $configuredExecutable -ErrorAction SilentlyContinue
            if ($null -eq $command) { throw "Command not found on PATH: $configuredExecutable" }
            $resolvedExecutable = if ($command.Source) { $command.Source } else { $command.Name }
        }

        $arguments = @($gate.arguments | ForEach-Object { [string]$_ })
        $header = @(
            "gate: $gateName",
            "repository: $repoPath",
            "startedAt: $($started.ToString('o'))",
            "executable: $resolvedExecutable",
            "arguments: $($arguments -join ' ')"
        ) -join [Environment]::NewLine

        Push-Location $repoPath
        try {
            $LASTEXITCODE = 0
            $output = @(& $resolvedExecutable @arguments 2>&1 | ForEach-Object { $_.ToString() })
            $exitCode = if ($null -eq $LASTEXITCODE) { 0 } else { [int]$LASTEXITCODE }
        }
        finally {
            Pop-Location
        }

        Write-DevKitText -Path $logPath -Content ($header + [Environment]::NewLine + [Environment]::NewLine + ($output -join [Environment]::NewLine) + [Environment]::NewLine)
        if ($exitCode -eq 0) {
            $status = 'passed'
            $message = 'Command completed successfully.'
        }
        else {
            $status = 'failed'
            $message = "Command exited with code $exitCode."
        }
    }
    catch {
        $status = if ($required) { 'failed' } else { 'skipped' }
        $message = $_.Exception.Message
        Write-DevKitText -Path $logPath -Content ("gate: $gateName" + [Environment]::NewLine + "error: $message" + [Environment]::NewLine)
    }
    finally {
        $stopwatch.Stop()
    }

    $results.Add([pscustomobject][ordered]@{
        name = $gateName
        repository = [string]$gate.repository
        required = $required
        status = $status
        exitCode = $exitCode
        durationSeconds = [Math]::Round($stopwatch.Elapsed.TotalSeconds, 3)
        message = $message
        log = [System.IO.Path]::GetRelativePath($taskPath, $logPath).Replace('\', '/')
    })
    Write-Host "[$status] $gateName - $message"
}

if ($enabledGates.Count -eq 0) {
    $overallStatus = 'no-enabled-gates'
}
elseif (@($results | Where-Object { $_.required -and $_.status -ne 'passed' }).Count -gt 0) {
    $overallStatus = 'failed'
}
else {
    $overallStatus = 'passed'
}

$summary = [ordered]@{
    schemaVersion = 1
    taskId = [string]$task.taskId
    runId = $runId
    startedAt = [DateTimeOffset]::Now.ToString('o')
    overallStatus = $overallStatus
    results = @($results)
}
$summaryPath = Join-Path $runPath 'quality-summary.json'
Write-DevKitJson -Path $summaryPath -Value $summary

$reportLines = [System.Collections.Generic.List[string]]::new()
$reportLines.Add('')
$reportLines.Add("## 自动化质量门运行 $runId")
$reportLines.Add('')
$summaryEvidence = '`' + "evidence/quality-gates/$runId/quality-summary.json" + '`'
$reportLines.Add("总结果：**$overallStatus** — 证据：$summaryEvidence")
$reportLines.Add('')
$reportLines.Add('| 质量门 | 仓库 | 必须通过 | 状态 | 退出码 | 日志 |')
$reportLines.Add('|---|---|---:|---|---:|---|')
foreach ($result in $results) {
    $logCell = '`' + [string]$result.log + '`'
    $reportLines.Add("| $($result.name) | $($result.repository) | $($result.required) | $($result.status) | $($result.exitCode) | $logCell |")
}
Write-DevKitText -Path (Join-Path $runPath 'REPORT.md') -Content (($reportLines -join [Environment]::NewLine) + [Environment]::NewLine)
Write-Host '请在 TEST-REPORT.md 引用本次适用证据并更新验收覆盖；脚本不覆盖人工交接摘要。'

Write-Host "Quality summary: $summaryPath"
if ($overallStatus -eq 'failed') {
    throw "One or more required quality gates failed for $TaskId."
}

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TaskPath,
    [Parameter(Mandatory)][ValidateSet('spec-review', 'design', 'plan', 'implementation', 'verification', 'acceptance', 'completion')][string]$ReadyFor
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$resolvedTaskPath = [System.IO.Path]::GetFullPath($TaskPath)
$manifest = Get-DevKitTaskManifest $resolvedTaskPath
$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

$requiredFiles = [System.Collections.Generic.List[string]]::new()
foreach ($file in @('task.json', 'REQUIREMENT.md', 'DISCOVERY.md', 'SPEC.md')) { $requiredFiles.Add($file) }

if ([string]$manifest.track -eq 'new-project') {
    $requiredFiles.Add('WORKFLOW.md')
}
elseif ([string]$manifest.track -eq 'legacy-modernization') {
    foreach ($file in @('LEGACY-BASELINE.md', 'LEGACY-KNOWLEDGE.md', 'WORKFLOW.md')) { $requiredFiles.Add($file) }
}

if ($ReadyFor -in @('plan', 'implementation', 'verification', 'acceptance', 'completion')) {
    $requiredFiles.Add('DESIGN.md')
    if ([string]$manifest.track -eq 'legacy-modernization') {
        $requiredFiles.Add('TRANSFORMATION-BRIEF.md')
    }
}
if ($ReadyFor -in @('implementation', 'verification', 'acceptance', 'completion')) {
    foreach ($file in @('PLAN.md', 'TASKS.md', 'DECISIONS.md')) { $requiredFiles.Add($file) }
    if ([string]$manifest.track -eq 'new-project') {
        $requiredFiles.Add('TECHNICAL-PROFILE.md')
    }
    elseif ([string]$manifest.track -ne 'legacy-modernization') {
        $errors.Add("Unsupported task track: $($manifest.track)")
    }
}
if ($ReadyFor -in @('verification', 'acceptance', 'completion')) {
    foreach ($file in @('CHANGES.md', 'REVIEW.md', 'TEST-REPORT.md')) { $requiredFiles.Add($file) }
}
if ($ReadyFor -eq 'completion') {
    $requiredFiles.Add('ACCEPTANCE.md')
}

foreach ($file in $requiredFiles | Select-Object -Unique) {
    $path = Join-Path $resolvedTaskPath $file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $errors.Add("Required artifact missing: $file")
    }
    elseif ((Get-Item -LiteralPath $path).Length -lt 40) {
        $errors.Add("Required artifact is unexpectedly empty: $file")
    }
}

$approvalRequirements = [ordered]@{
    design = @('spec')
    plan = @('spec', 'design')
    implementation = @('spec', 'design', 'plan')
    verification = @('spec', 'design', 'plan')
    acceptance = @('spec', 'design', 'plan')
    completion = @('spec', 'design', 'plan', 'acceptance')
}
if ($approvalRequirements.Contains($ReadyFor)) {
    foreach ($gate in $approvalRequirements[$ReadyFor]) {
        $property = $manifest.approvals.PSObject.Properties[$gate]
        if ($null -eq $property -or [string]$property.Value.status -ne 'approved') {
            $errors.Add("Approval gate is not approved: $gate")
        }
    }
}

if ($ReadyFor -in @('acceptance', 'completion')) {
    $summary = Get-LatestDevKitQualitySummary $resolvedTaskPath
    if ($null -eq $summary) {
        $warnings.Add('No quality-gate summary exists. Confirm that the workspace has no enabled gates or run them before acceptance.')
    }
    elseif ([string]$summary.overallStatus -ne 'passed') {
        $acceptanceApproved = [string]$manifest.approvals.acceptance.status -eq 'approved'
        if ($ReadyFor -eq 'completion' -and $acceptanceApproved) {
            $warnings.Add("Latest quality-gate status is '$($summary.overallStatus)'; completion relies on the developer's recorded acceptance override.")
        }
        else {
            $errors.Add("Latest quality-gate status is '$($summary.overallStatus)', not 'passed'.")
        }
    }
}

foreach ($warning in $warnings) { Write-Warning $warning }
if ($errors.Count -gt 0) {
    foreach ($problem in $errors) { Write-Error $problem }
    throw "Task $($manifest.taskId) is not ready for $ReadyFor; $($errors.Count) error(s)."
}

Write-Host "Task $($manifest.taskId) is structurally ready for $ReadyFor with $($warnings.Count) warning(s)."

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TaskPath,
    [Parameter(Mandatory)][ValidateSet('spec', 'design', 'plan', 'acceptance')][string]$Gate,
    [Parameter(Mandatory)][ValidateSet('approved', 'changes-requested', 'revoked', 'pending')][string]$Status,
    [Parameter(Mandatory)][string]$ApprovedBy,
    [string]$Notes = '',
    [string]$OverrideReason = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DevKit.Common.ps1')

$resolvedTaskPath = [System.IO.Path]::GetFullPath($TaskPath)
$manifest = Get-DevKitTaskManifest $resolvedTaskPath
$isPlanFirst = (Get-DevKitTaskWorkflow $manifest) -eq 'plan-first'
if ($isPlanFirst -and $Gate -ne 'acceptance') {
    throw 'plan-first tasks do not require spec/design/plan approvals. Record scope and key decisions in PLAN.md.'
}

function Test-ApprovalIsApproved {
    param([string]$Name)
    $property = $manifest.approvals.PSObject.Properties[$Name]
    return $null -ne $property -and [string]$property.Value.status -eq 'approved'
}

if ($isPlanFirst -and [string]::IsNullOrWhiteSpace($Notes)) {
    throw 'Record the actual decision scope, code version, evidence and remaining risks with -Notes; ApprovedBy is not identity verification.'
}

if ($Status -eq 'approved' -and -not $isPlanFirst) {
    if ($Gate -in @('design', 'plan', 'acceptance') -and -not (Test-ApprovalIsApproved 'spec')) {
        throw "Spec must be approved before approving $Gate."
    }
    if ($Gate -in @('plan', 'acceptance') -and -not (Test-ApprovalIsApproved 'design')) {
        throw "Design must be approved before approving $Gate."
    }
    if ($Gate -eq 'acceptance' -and -not (Test-ApprovalIsApproved 'plan')) {
        throw 'Plan must be approved before acceptance.'
    }
    if ($Gate -eq 'acceptance') {
        $summary = Get-LatestDevKitQualitySummary $resolvedTaskPath
        if (($null -eq $summary -or [string]$summary.overallStatus -ne 'passed') -and [string]::IsNullOrWhiteSpace($OverrideReason)) {
            throw 'Acceptance requires a passing quality summary, or an explicit -OverrideReason recorded by the developer.'
        }
    }
}

$timestamp = [DateTimeOffset]::Now.ToString('o')
$approvalProperty = $manifest.approvals.PSObject.Properties[$Gate]
if ($null -eq $approvalProperty) {
    throw "Task manifest does not define approval gate '$Gate'."
}

$combinedNotes = $Notes
if (-not [string]::IsNullOrWhiteSpace($OverrideReason)) {
    $combinedNotes = (($Notes, "Override reason: $OverrideReason") | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join ' | '
}
$approvalProperty.Value.status = $Status
$approvalProperty.Value.by = $ApprovedBy
$approvalProperty.Value.at = $timestamp
$approvalProperty.Value.notes = $combinedNotes

if ($null -eq $manifest.PSObject.Properties['approvalHistory']) {
    $manifest | Add-Member -NotePropertyName approvalHistory -NotePropertyValue @()
}
$event = [pscustomobject][ordered]@{
    gate = $Gate
    status = $Status
    by = $ApprovedBy
    at = $timestamp
    notes = $combinedNotes
}
$manifest.approvalHistory = @($manifest.approvalHistory) + $event
$manifest.updatedAt = $timestamp

if (-not $isPlanFirst -and $Status -eq 'changes-requested') {
    $manifest.status = "$Gate-changes-requested"
}
elseif ($isPlanFirst -and [string]::IsNullOrWhiteSpace($Notes)) {
    throw 'Record the actual decision scope, code version, evidence and remaining risks with -Notes; ApprovedBy is not identity verification.'
}

if ($Status -eq 'approved' -and -not $isPlanFirst) {
    $manifest.status = switch ($Gate) {
        'spec' { 'specified' }
        'design' { 'designed' }
        'plan' { 'ready-for-implementation' }
        'acceptance' { 'accepted' }
    }
}

Write-DevKitJson -Path (Join-Path $resolvedTaskPath 'task.json') -Value $manifest
Write-Host "Recorded $Gate approval status '$Status' for $($manifest.taskId) by $ApprovedBy."

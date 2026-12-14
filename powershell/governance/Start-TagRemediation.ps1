<#
.SYNOPSIS
    Starts remediation tasks for tag inheritance policy assignments.

.DESCRIPTION
    Policies with the Modify effect only act when a resource is created or updated.
    Existing resources stay non-compliant until a remediation task runs. This script
    finds the matching assignments at a management group and starts one remediation
    task for each.

    Supports -WhatIf, so you can see what would start before anything happens.

.PARAMETER ManagementGroupName
    Management group where the assignments live.

.PARAMETER AssignmentNameLike
    Wildcard filter for assignment names. Defaults to 'inh-*', the naming used in the
    bicep/governance/required-tags template in this repository.

.EXAMPLE
    ./Start-TagRemediation.ps1 -ManagementGroupName landingzones -WhatIf

.NOTES
    Author: Darius James
    Needs Az.Resources and Az.PolicyInsights, and Resource Policy Contributor (or higher)
    on the management group.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupName,

    [string] $AssignmentNameLike = 'inh-*'
)

$scope = "/providers/Microsoft.Management/managementGroups/$ManagementGroupName"
$assignments = @(Get-AzPolicyAssignment -Scope $scope | Where-Object { $_.Name -like $AssignmentNameLike })

if ($assignments.Count -eq 0) {
    Write-Warning "No assignments matching '$AssignmentNameLike' found at $scope."
    return
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmm'

foreach ($a in $assignments) {
    $name = "remediate-$($a.Name)-$stamp"
    if ($PSCmdlet.ShouldProcess($a.Name, 'Start policy remediation')) {
        Start-AzPolicyRemediation -Name $name -PolicyAssignmentId $a.Id -ManagementGroupName $ManagementGroupName |
            Select-Object Name, ProvisioningState, PolicyAssignmentId
    }
}

<#
.SYNOPSIS
    Reports standing privileged role assignments and flags the risky ones.

.DESCRIPTION
    Lists active assignments of highly privileged Azure roles at a scope and below,
    and adds a finding to each one that breaks a common rule:

      - DirectUser:  a privileged role assigned straight to a user instead of a group
      - Guest:       a privileged role held by a guest account (#EXT# in the sign-in name)
      - Orphaned:    the principal no longer exists in Entra ID (ObjectType Unknown)

    Eligible assignments in Privileged Identity Management are not returned by
    Get-AzRoleAssignment, so everything this script reports is standing access that
    is active right now. That is exactly the list worth reviewing.

.PARAMETER Scope
    Scope to report on, for example a management group or subscription ID. Defaults to
    the subscription in the current Az context.

.PARAMETER RoleName
    Roles treated as privileged. Defaults to Owner, User Access Administrator,
    Role Based Access Control Administrator and Contributor.

.PARAMETER FindingsOnly
    Only return assignments that have at least one finding.

.EXAMPLE
    ./Get-PrivilegedRoleAssignment.ps1 | Format-Table Role, DisplayName, ObjectType, Finding

.EXAMPLE
    ./Get-PrivilegedRoleAssignment.ps1 -Scope /providers/Microsoft.Management/managementGroups/platform -FindingsOnly |
        Export-Csv ./privileged-access.csv -NoTypeInformation

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, and Reader on the scope. Resolving display names
    needs directory read permissions in Entra ID.
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string] $Scope,

    [ValidateNotNullOrEmpty()]
    [string[]] $RoleName = @(
        'Owner'
        'User Access Administrator'
        'Role Based Access Control Administrator'
        'Contributor'
    ),

    [switch] $FindingsOnly
)

$ErrorActionPreference = 'Stop'

if (-not $Scope) {
    $context = Get-AzContext
    if (-not $context -or -not $context.Subscription) {
        throw 'No subscription in the current context. Run Connect-AzAccount or pass -Scope.'
    }
    $Scope = "/subscriptions/$($context.Subscription.Id)"
}

$assignments = Get-AzRoleAssignment -Scope $Scope | Where-Object { $RoleName -contains $_.RoleDefinitionName }

foreach ($a in $assignments) {
    $findings = [System.Collections.Generic.List[string]]::new()
    if ($a.ObjectType -eq 'User') { $findings.Add('DirectUser') }
    if ($a.SignInName -like '*#EXT#*') { $findings.Add('Guest') }
    if ($a.ObjectType -eq 'Unknown') { $findings.Add('Orphaned') }

    if ($FindingsOnly -and $findings.Count -eq 0) { continue }

    [pscustomobject]@{
        Role        = $a.RoleDefinitionName
        DisplayName = $a.DisplayName
        SignInName  = $a.SignInName
        ObjectType  = $a.ObjectType
        ObjectId    = $a.ObjectId
        Scope       = $a.Scope
        AtScope     = $a.Scope -eq $Scope
        Finding     = $findings -join ', '
    }
}

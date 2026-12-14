<#
.SYNOPSIS
    Shows the management group and subscription hierarchy of a tenant as a tree.

.DESCRIPTION
    Reads the management group hierarchy from a starting group (by default the tenant
    root group) and prints it as an indented tree, or returns one object per node so
    you can filter or export it.

    Useful on day one in an unfamiliar tenant, before a landing zone review, or simply
    to see where a subscription sits and which policies it will inherit.

.PARAMETER ManagementGroupName
    Group to start from. Defaults to the tenant root group of the current context.

.PARAMETER AsObject
    Return objects (Depth, Type, DisplayName, Name, Path) instead of printing a tree.

.EXAMPLE
    ./Show-AzureHierarchy.ps1

    Tenant Root Group (mg)
    ├── Landing Zones (mg)
    │   └── Corp (mg)
    │       └── sub-app-prod (sub)
    └── Platform (mg)
        ├── Connectivity (mg)
        │   └── sub-connectivity (sub)
        └── Identity (mg)

.EXAMPLE
    ./Show-AzureHierarchy.ps1 -AsObject | Where-Object Type -eq 'Subscription' | Export-Csv ./subscriptions.csv -NoTypeInformation

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, and Management Group Reader (or Reader) on the starting group.
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupName,

    [switch] $AsObject
)

$ErrorActionPreference = 'Stop'

if (-not $ManagementGroupName) {
    $context = Get-AzContext
    if (-not $context) {
        throw 'Not signed in. Run Connect-AzAccount first, or pass -ManagementGroupName.'
    }
    # The tenant root group always has the tenant ID as its name.
    $ManagementGroupName = $context.Tenant.Id
}

$root = Get-AzManagementGroup -GroupName $ManagementGroupName -Expand -Recurse

function ConvertTo-HierarchyNode {
    param($Node, [int] $Depth, [string] $ParentPath)

    $isSubscription = [string]$Node.Type -match 'subscriptions'
    $path = if ($ParentPath) { "$ParentPath/$($Node.DisplayName)" } else { $Node.DisplayName }

    [pscustomobject]@{
        Depth       = $Depth
        Type        = if ($isSubscription) { 'Subscription' } else { 'ManagementGroup' }
        DisplayName = $Node.DisplayName
        Name        = $Node.Name
        Path        = $path
    }

    $children = @($Node.Children | Where-Object { $_ } | Sort-Object { [string]$_.Type -match 'subscriptions' }, DisplayName)
    foreach ($child in $children) {
        ConvertTo-HierarchyNode -Node $child -Depth ($Depth + 1) -ParentPath $path
    }
}

$nodes = @(ConvertTo-HierarchyNode -Node $root -Depth 0 -ParentPath '')

if ($AsObject) {
    return $nodes
}

# Draw the tree. For each node, work out whether it is the last child at its depth,
# and whether each ancestor was the last child, to choose the right connectors.
for ($i = 0; $i -lt $nodes.Count; $i++) {
    $n = $nodes[$i]
    $label = '{0} ({1})' -f $n.DisplayName, $(if ($n.Type -eq 'Subscription') { 'sub' } else { 'mg' })

    if ($n.Depth -eq 0) {
        Write-Output $label
        continue
    }

    $prefix = ''
    for ($d = 1; $d -lt $n.Depth; $d++) {
        $ancestorHasSibling = $false
        for ($j = $i + 1; $j -lt $nodes.Count -and $nodes[$j].Depth -ge $d; $j++) {
            if ($nodes[$j].Depth -eq $d) { $ancestorHasSibling = $true; break }
        }
        $prefix += if ($ancestorHasSibling) { '│   ' } else { '    ' }
    }

    $isLast = $true
    for ($j = $i + 1; $j -lt $nodes.Count -and $nodes[$j].Depth -ge $n.Depth; $j++) {
        if ($nodes[$j].Depth -eq $n.Depth) { $isLast = $false; break }
    }

    Write-Output ($prefix + $(if ($isLast) { '└── ' } else { '├── ' }) + $label)
}

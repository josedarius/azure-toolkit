<#
.SYNOPSIS
    Lists resource groups that are missing one or more required tags.

.DESCRIPTION
    Queries Azure Resource Graph across every subscription the signed-in identity can
    read, so it runs in seconds even on large estates. Each result says which of the
    required tags are missing.

    Needs the Az.ResourceGraph module and Reader access on the subscriptions you want
    to include.

.PARAMETER RequiredTag
    Tag names that every resource group must have. Defaults to Owner, CostCenter and
    Environment.

.PARAMETER ManagementGroup
    Limit the query to one management group. Without it, every subscription in the
    current context is searched.

.PARAMETER Path
    Optional CSV path. When set, results are also written to that file.

.EXAMPLE
    ./Get-UntaggedResourceGroup.ps1 | Format-Table

.EXAMPLE
    ./Get-UntaggedResourceGroup.ps1 -ManagementGroup landingzones -Path ./untagged.csv

.NOTES
    Author: Darius James
    Blog post: https://cloudwithdarius.de/blog/tagging-that-survives-real-teams/
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string[]] $RequiredTag = @('Owner', 'CostCenter', 'Environment'),

    [string] $ManagementGroup,

    [string] $Path
)

$conditions = $RequiredTag | ForEach-Object { "isempty(tostring(tags['$_']))" }

$query = @"
resourcecontainers
| where type == 'microsoft.resources/subscriptions/resourcegroups'
| where $($conditions -join ' or ')
| project subscriptionId, resourceGroup, location, tags
| order by subscriptionId asc, resourceGroup asc
"@

$search = @{ Query = $query; First = 1000 }
if ($ManagementGroup) { $search.ManagementGroup = $ManagementGroup }

$rows = [System.Collections.Generic.List[object]]::new()
do {
    $page = Search-AzGraph @search
    # Newer Az.ResourceGraph versions return a response object with .Data; older ones return rows.
    $data = if ($null -ne $page.Data) { $page.Data } else { $page }
    foreach ($r in $data) { $rows.Add($r) }
    $search.SkipToken = $page.SkipToken
} while ($page.SkipToken)

$result = foreach ($r in $rows) {
    $tags = @{}
    if ($r.tags) {
        foreach ($p in $r.tags.PSObject.Properties) { $tags[$p.Name] = $p.Value }
    }
    [pscustomobject]@{
        SubscriptionId = $r.subscriptionId
        ResourceGroup  = $r.resourceGroup
        Location       = $r.location
        MissingTags    = ($RequiredTag | Where-Object { [string]::IsNullOrWhiteSpace($tags[$_]) }) -join ', '
    }
}

if ($Path) {
    $result | Export-Csv -Path $Path -NoTypeInformation -Encoding utf8
    Write-Verbose "Wrote $(@($result).Count) rows to $Path"
}

$result

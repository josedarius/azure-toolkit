<#
.SYNOPSIS
    Summarises Azure Policy compliance by assignment and rule, across every subscription you can see.

.DESCRIPTION
    Reads policy states from Azure Resource Graph and returns one row per assignment and
    policy definition reference, with compliant and non-compliant counts and a compliance
    percentage. Rules with the most non-compliant resources come first.

    Use it to decide when a report-only assignment is ready to enforce, and to track the
    numbers week by week.

    Read-only. Nothing is changed.

.PARAMETER ManagementGroup
    Limit the query to one management group.

.PARAMETER AssignmentName
    Only include assignments whose name or display name matches this wildcard pattern.

.PARAMETER NonCompliantOnly
    Only return rules with at least one non-compliant resource.

.PARAMETER Path
    Optional CSV path for the results.

.EXAMPLE
    ./Get-PolicyComplianceSummary.ps1 -ManagementGroup myorg -NonCompliantOnly | Format-Table

.EXAMPLE
    ./Get-PolicyComplianceSummary.ps1 -AssignmentName '*baseline*' -Path ./compliance.csv

.NOTES
    Author: Darius James
    Needs Az.ResourceGraph and Reader access.
    Blog post: https://cloudwithdarius.de/blog/landing-zones-policy-baseline/
#>
[CmdletBinding()]
param(
    [string] $ManagementGroup,

    [string] $AssignmentName = '*',

    [switch] $NonCompliantOnly,

    [string] $Path
)

$ErrorActionPreference = 'Stop'

$query = @'
policyresources
| where type =~ 'microsoft.policyinsights/policystates'
| extend assignmentId = tolower(tostring(properties.policyAssignmentId)),
         assignmentName = tostring(properties.policyAssignmentName),
         rule = tostring(properties.policyDefinitionReferenceId),
         definition = tostring(properties.policyDefinitionName),
         state = tostring(properties.complianceState)
| summarize Compliant = countif(state =~ 'Compliant'), NonCompliant = countif(state =~ 'NonCompliant')
    by assignmentId, assignmentName, rule, definition
'@

$search = @{ Query = $query; First = 1000 }
if ($ManagementGroup) { $search.ManagementGroup = $ManagementGroup }

$rows = [System.Collections.Generic.List[object]]::new()
do {
    $page = Search-AzGraph @search
    $data = if ($null -ne $page.Data) { $page.Data } else { $page }
    foreach ($r in $data) { $rows.Add($r) }
    $search.SkipToken = $page.SkipToken
} while ($page.SkipToken)

$results = foreach ($r in $rows) {
    if ($r.assignmentName -notlike $AssignmentName) { continue }
    $compliant = [int]$r.Compliant
    $nonCompliant = [int]$r.NonCompliant
    if ($NonCompliantOnly -and $nonCompliant -eq 0) { continue }

    $total = $compliant + $nonCompliant
    [pscustomobject]@{
        Assignment   = $r.assignmentName
        # Single policy assignments have no reference ID; show the definition instead.
        Rule         = if ($r.rule) { $r.rule } else { $r.definition }
        Compliant    = $compliant
        NonCompliant = $nonCompliant
        Percent      = if ($total) { [math]::Round(100 * $compliant / $total, 1) } else { 100 }
        AssignmentId = $r.assignmentId
    }
}

$results = @($results | Sort-Object @{ e = 'NonCompliant'; Descending = $true }, Assignment, Rule)

if ($Path) {
    $results | Export-Csv -Path $Path -NoTypeInformation -Encoding utf8
    Write-Verbose "Wrote $($results.Count) rows to $Path"
}

$results

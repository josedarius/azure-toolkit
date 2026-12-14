<#
.SYNOPSIS
    Shows where the money goes: cost grouped by resource group, service, region or a tag.

.DESCRIPTION
    Calls the Cost Management Query API for a subscription or a resource group and returns
    one row per group, sorted by cost, with each group's share of the total.

    Group by a tag with -TagName to see how much spend has no owner. Cost without the tag
    is reported as "(untagged)", which is usually the number worth taking to the next
    platform meeting.

    Read-only. Cost data in Azure lags by 8 to 24 hours, so today's spend is not complete.

.PARAMETER SubscriptionId
    Subscription to report on. Defaults to the subscription of the current Az context.

.PARAMETER ResourceGroupName
    Limit the report to one resource group.

.PARAMETER GroupBy
    Dimension to group by: ResourceGroupName, ServiceName, ResourceLocation or MeterCategory.

.PARAMETER TagName
    Group by the values of this tag instead of a dimension.

.PARAMETER Timeframe
    MonthToDate, TheLastMonth or WeekToDate.

.PARAMETER CostType
    ActualCost shows reservations and savings plans when they are bought.
    AmortizedCost spreads them over their term, which is better for showback.

.PARAMETER Path
    Optional CSV path for the results.

.EXAMPLE
    ./Get-CostBreakdown.ps1 | Format-Table

.EXAMPLE
    ./Get-CostBreakdown.ps1 -TagName CostCenter -Timeframe TheLastMonth -CostType AmortizedCost

.EXAMPLE
    ./Get-CostBreakdown.ps1 -ResourceGroupName rg-app-prod -GroupBy ServiceName

.NOTES
    Author: Darius James
    Needs Az.Accounts and Cost Management Reader (or Reader) on the scope.
    Blog post: https://cloudwithdarius.de/blog/azure-from-zero-cost-basics/
#>
[CmdletBinding(DefaultParameterSetName = 'Dimension')]
param(
    [ValidatePattern('^[0-9a-fA-F-]{36}$')]
    [string] $SubscriptionId,

    [string] $ResourceGroupName,

    [Parameter(ParameterSetName = 'Dimension')]
    [ValidateSet('ResourceGroupName', 'ServiceName', 'ResourceLocation', 'MeterCategory')]
    [string] $GroupBy = 'ResourceGroupName',

    [Parameter(Mandatory, ParameterSetName = 'Tag')]
    [ValidateNotNullOrEmpty()]
    [string] $TagName,

    [ValidateSet('MonthToDate', 'TheLastMonth', 'WeekToDate')]
    [string] $Timeframe = 'MonthToDate',

    [ValidateSet('ActualCost', 'AmortizedCost')]
    [string] $CostType = 'ActualCost',

    [string] $Path,

    [ValidateRange(0, 10)]
    [int] $MaxRetry = 3
)

$ErrorActionPreference = 'Stop'

$context = Get-AzContext
if (-not $context) {
    throw 'Not signed in. Run Connect-AzAccount first.'
}
if (-not $SubscriptionId) { $SubscriptionId = $context.Subscription.Id }

$scope = "/subscriptions/$SubscriptionId"
if ($ResourceGroupName) { $scope += "/resourceGroups/$ResourceGroupName" }

$grouping = if ($PSCmdlet.ParameterSetName -eq 'Tag') {
    @{ type = 'TagKey'; name = $TagName }
}
else {
    @{ type = 'Dimension'; name = $GroupBy }
}

$body = @{
    type      = $CostType
    timeframe = $Timeframe
    dataset   = @{
        granularity = 'None'
        aggregation = @{ totalCost = @{ name = 'Cost'; function = 'Sum' } }
        grouping    = @($grouping)
    }
} | ConvertTo-Json -Depth 6

$armUrl = $context.Environment.ResourceManagerUrl.TrimEnd('/')
$uri = "$armUrl$scope/providers/Microsoft.CostManagement/query?api-version=2023-11-01"

$rows = [System.Collections.Generic.List[object]]::new()
$columns = $null

while ($uri) {
    $attempt = 0
    while ($true) {
        $response = Invoke-AzRestMethod -Uri $uri -Method POST -Payload $body
        if ($response.StatusCode -eq 200) { break }

        # Cost Management throttles hard. Wait as long as it asks, then try again.
        if ($response.StatusCode -eq 429 -and $attempt -lt $MaxRetry) {
            $attempt++
            $wait = 30
            $retryAfter = $response.Headers | Where-Object Key -Like '*retry-after' | Select-Object -First 1
            if ($retryAfter) { $wait = [int]@($retryAfter.Value)[0] }
            Write-Verbose "Throttled. Waiting $wait seconds (attempt $attempt of $MaxRetry)."
            Start-Sleep -Seconds $wait
            continue
        }
        throw "Cost Management query failed with HTTP $($response.StatusCode): $($response.Content)"
    }

    $result = ($response.Content | ConvertFrom-Json).properties
    if (-not $columns) { $columns = @($result.columns.name) }
    foreach ($r in $result.rows) { $rows.Add($r) }
    $uri = $result.nextLink
}

if ($rows.Count -eq 0) {
    Write-Warning "No cost found for $scope in $Timeframe."
    return
}

$costIndex = [array]::IndexOf($columns, 'Cost')
$currencyIndex = [array]::IndexOf($columns, 'Currency')
$groupColumn = if ($PSCmdlet.ParameterSetName -eq 'Tag') { 'TagValue' } else { $GroupBy }
$groupIndex = [array]::IndexOf($columns, $groupColumn)
if ($costIndex -lt 0 -or $groupIndex -lt 0) {
    throw "Unexpected response columns: $($columns -join ', ')"
}

# Sum per group. In tag mode the same untagged spend can arrive in several rows.
$totals = @{}
$currency = $null
foreach ($r in $rows) {
    $key = [string]$r[$groupIndex]
    if ([string]::IsNullOrWhiteSpace($key)) { $key = '(untagged)' }
    $totals[$key] = [decimal]$totals[$key] + [decimal]$r[$costIndex]
    if ($currencyIndex -ge 0 -and -not $currency) { $currency = $r[$currencyIndex] }
}

$grandTotal = ($totals.Values | Measure-Object -Sum).Sum

$results = $totals.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
    [pscustomobject]@{
        Group    = $_.Key
        Cost     = [math]::Round($_.Value, 2)
        Currency = $currency
        Share    = if ($grandTotal) { [math]::Round(100 * $_.Value / $grandTotal, 1) } else { 0 }
    }
}

Write-Verbose ("Total {0:N2} {1} for {2}, {3}" -f $grandTotal, $currency, $scope, $Timeframe)

if ($Path) {
    $results | Export-Csv -Path $Path -NoTypeInformation -Encoding utf8
    Write-Verbose "Wrote $(@($results).Count) rows to $Path"
}

$results

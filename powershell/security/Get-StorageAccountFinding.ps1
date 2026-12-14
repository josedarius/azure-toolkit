<#
.SYNOPSIS
    Checks every storage account for the settings that most often leave data exposed.

.DESCRIPTION
    Reads storage account settings with Azure Resource Graph, across every subscription
    you can see, and reports these findings:

      OpenNetwork      public network access on, and the firewall allows all networks
      SharedKey        account keys and SAS signed with keys can still be used
      OldTls           minimum TLS version below 1.2
      AnonymousBlob    anonymous read access to blobs is allowed
      HttpAllowed      secure transfer (HTTPS only) is switched off

    Read-only. Nothing is changed.

.PARAMETER ManagementGroup
    Limit the query to one management group.

.PARAMETER FindingsOnly
    Only return accounts with at least one finding.

.PARAMETER Path
    Optional CSV path for the results.

.EXAMPLE
    ./Get-StorageAccountFinding.ps1 -FindingsOnly | Format-Table Name, ResourceGroup, Findings

.EXAMPLE
    ./Get-StorageAccountFinding.ps1 -Path ./storage-review.csv

.NOTES
    Author: Darius James
    Needs Az.ResourceGraph and Reader access.
    Blog post: https://cloudwithdarius.de/blog/azure-from-zero-storage-accounts/
#>
[CmdletBinding()]
param(
    [string] $ManagementGroup,

    [switch] $FindingsOnly,

    [string] $Path
)

$ErrorActionPreference = 'Stop'

$query = @'
resources
| where type =~ 'microsoft.storage/storageaccounts'
| project name, resourceGroup, subscriptionId, location,
    publicNetworkAccess = tostring(properties.publicNetworkAccess),
    defaultAction = tostring(properties.networkAcls.defaultAction),
    allowSharedKeyAccess = properties.allowSharedKeyAccess,
    minimumTlsVersion = tostring(properties.minimumTlsVersion),
    allowBlobPublicAccess = properties.allowBlobPublicAccess,
    supportsHttpsTrafficOnly = properties.supportsHttpsTrafficOnly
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
    $findings = [System.Collections.Generic.List[string]]::new()

    # An empty publicNetworkAccess means the property was never set, which behaves as Enabled.
    if ($r.publicNetworkAccess -ne 'Disabled' -and $r.defaultAction -ne 'Deny') { $findings.Add('OpenNetwork') }
    # Shared key access is allowed unless it has been explicitly switched off.
    if ($r.allowSharedKeyAccess -ne $false) { $findings.Add('SharedKey') }
    if ($r.minimumTlsVersion -notin @('TLS1_2', 'TLS1_3')) { $findings.Add('OldTls') }
    if ($r.allowBlobPublicAccess -eq $true) { $findings.Add('AnonymousBlob') }
    if ($r.supportsHttpsTrafficOnly -eq $false) { $findings.Add('HttpAllowed') }

    if ($FindingsOnly -and $findings.Count -eq 0) { continue }

    [pscustomobject]@{
        Name           = $r.name
        ResourceGroup  = $r.resourceGroup
        SubscriptionId = $r.subscriptionId
        Location       = $r.location
        Findings       = $findings -join ', '
        FindingCount   = $findings.Count
    }
}

if ($Path) {
    $results | Export-Csv -Path $Path -NoTypeInformation -Encoding utf8
    Write-Verbose "Wrote $(@($results).Count) rows to $Path"
}

$results

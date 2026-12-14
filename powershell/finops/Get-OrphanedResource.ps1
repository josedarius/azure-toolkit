<#
.SYNOPSIS
    Finds resources that are no longer attached to anything and usually just cost money.

.DESCRIPTION
    Uses Azure Resource Graph to find:
      - managed disks in the Unattached state
      - public IP addresses with no IP configuration and no NAT gateway
      - network interfaces not attached to a VM or a Private Endpoint
      - network security groups not associated with any subnet or NIC

    Read-only. Nothing is deleted. Review the output with the owners first: an
    "orphaned" disk is sometimes the only copy of something someone still needs.

.PARAMETER Type
    Which checks to run. Defaults to all of them.

.PARAMETER ManagementGroup
    Limit the query to one management group.

.PARAMETER Path
    Optional CSV path for the results.

.EXAMPLE
    ./Get-OrphanedResource.ps1 | Group-Object Kind | Select-Object Name, Count

.EXAMPLE
    ./Get-OrphanedResource.ps1 -Type Disk, PublicIp -Path ./orphans.csv

.NOTES
    Author: Darius James
    Needs Az.ResourceGraph and Reader access.
#>
[CmdletBinding()]
param(
    [ValidateSet('Disk', 'PublicIp', 'Nic', 'Nsg')]
    [string[]] $Type = @('Disk', 'PublicIp', 'Nic', 'Nsg'),

    [string] $ManagementGroup,

    [string] $Path
)

$checks = [ordered]@{
    Disk     = @"
resources
| where type =~ 'microsoft.compute/disks'
| where tostring(properties.diskState) =~ 'Unattached'
| project id, name, resourceGroup, subscriptionId, location, detail = strcat(tostring(sku.name), ' ', tostring(properties.diskSizeGB), ' GB')
"@
    PublicIp = @"
resources
| where type =~ 'microsoft.network/publicipaddresses'
| where isnull(properties.ipConfiguration) and isnull(properties.natGateway)
| project id, name, resourceGroup, subscriptionId, location, detail = strcat(tostring(sku.name), ' ', tostring(properties.publicIPAllocationMethod))
"@
    Nic      = @"
resources
| where type =~ 'microsoft.network/networkinterfaces'
| where isnull(properties.virtualMachine) and isnull(properties.privateEndpoint)
| project id, name, resourceGroup, subscriptionId, location, detail = ''
"@
    Nsg      = @"
resources
| where type =~ 'microsoft.network/networksecuritygroups'
| where isnull(properties.networkInterfaces) and isnull(properties.subnets)
| project id, name, resourceGroup, subscriptionId, location, detail = ''
"@
}

$results = foreach ($kind in $Type) {
    $search = @{ Query = $checks[$kind]; First = 1000 }
    if ($ManagementGroup) { $search.ManagementGroup = $ManagementGroup }

    do {
        $page = Search-AzGraph @search
        $data = if ($null -ne $page.Data) { $page.Data } else { $page }
        foreach ($r in $data) {
            [pscustomobject]@{
                Kind           = $kind
                Name           = $r.name
                ResourceGroup  = $r.resourceGroup
                SubscriptionId = $r.subscriptionId
                Location       = $r.location
                Detail         = $r.detail
                Id             = $r.id
            }
        }
        $search.SkipToken = $page.SkipToken
    } while ($page.SkipToken)
}

if ($Path) {
    $results | Export-Csv -Path $Path -NoTypeInformation -Encoding utf8
    Write-Verbose "Wrote $(@($results).Count) rows to $Path"
}

$results

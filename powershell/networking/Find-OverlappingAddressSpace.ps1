<#
.SYNOPSIS
    Finds virtual networks whose IPv4 address spaces overlap.

.DESCRIPTION
    Reads every virtual network's address space with Azure Resource Graph, across all
    subscriptions you can see, and reports each pair of ranges that overlap.

    Overlapping ranges are harmless until the day two networks need to talk: peering
    fails, VPN routes clash, and the only real fix is to readdress one of them. Run
    this before you peer anything new, and as a regular check on a growing estate.

    You can also pass a planned range with -Candidate to check it before you use it.

.PARAMETER Candidate
    One or more CIDR ranges you plan to use, for example 10.40.0.0/22. When set, the
    script reports only existing networks that overlap these ranges.

.PARAMETER ManagementGroup
    Limit the query to one management group.

.EXAMPLE
    ./Find-OverlappingAddressSpace.ps1 | Format-Table

.EXAMPLE
    ./Find-OverlappingAddressSpace.ps1 -Candidate 10.40.0.0/22

    Checks whether a new spoke range is free before you deploy it.

.NOTES
    Author: Darius James
    Needs Az.ResourceGraph and Reader access. IPv6 ranges are ignored.
#>
[CmdletBinding()]
param(
    [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$')]
    [string[]] $Candidate,

    [string] $ManagementGroup
)

$ErrorActionPreference = 'Stop'

function ConvertTo-IPv4Range {
    param([Parameter(Mandatory)] [string] $Cidr)

    $address, $bits = $Cidr.Split('/')
    $bits = [int]$bits
    if ($bits -lt 0 -or $bits -gt 32) { throw "Invalid prefix length in '$Cidr'." }

    $bytes = ([System.Net.IPAddress]::Parse($address)).GetAddressBytes()
    [uint64]$value = ([uint64]$bytes[0] -shl 24) + ([uint64]$bytes[1] -shl 16) + ([uint64]$bytes[2] -shl 8) + [uint64]$bytes[3]
    [uint64]$size = [math]::Pow(2, 32 - $bits)
    [uint64]$start = [math]::Floor($value / $size) * $size

    [pscustomobject]@{ Cidr = $Cidr; Start = $start; End = $start + $size - 1 }
}

function Test-RangeOverlap {
    param($A, $B)
    $A.Start -le $B.End -and $B.Start -le $A.End
}

$query = @'
resources
| where type =~ 'microsoft.network/virtualnetworks'
| mv-expand prefix = properties.addressSpace.addressPrefixes
| project vnet = name, resourceGroup, subscriptionId, prefix = tostring(prefix)
'@

$search = @{ Query = $query; First = 1000 }
if ($ManagementGroup) { $search.ManagementGroup = $ManagementGroup }

$ranges = [System.Collections.Generic.List[object]]::new()
do {
    $page = Search-AzGraph @search
    $data = if ($null -ne $page.Data) { $page.Data } else { $page }
    foreach ($r in $data) {
        if ($r.prefix -notmatch '^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$') { continue }
        $range = ConvertTo-IPv4Range -Cidr $r.prefix
        $ranges.Add([pscustomobject]@{
                VNet           = $r.vnet
                ResourceGroup  = $r.resourceGroup
                SubscriptionId = $r.subscriptionId
                Cidr           = $range.Cidr
                Start          = $range.Start
                End            = $range.End
            })
    }
    $search.SkipToken = $page.SkipToken
} while ($page.SkipToken)

if ($Candidate) {
    foreach ($c in $Candidate) {
        $cr = ConvertTo-IPv4Range -Cidr $c
        foreach ($r in $ranges) {
            if (Test-RangeOverlap -A $cr -B $r) {
                [pscustomobject]@{
                    Candidate      = $c
                    VNet           = $r.VNet
                    Cidr           = $r.Cidr
                    ResourceGroup  = $r.ResourceGroup
                    SubscriptionId = $r.SubscriptionId
                }
            }
        }
    }
    return
}

for ($i = 0; $i -lt $ranges.Count; $i++) {
    for ($j = $i + 1; $j -lt $ranges.Count; $j++) {
        $a = $ranges[$i]
        $b = $ranges[$j]
        # Two prefixes on the same VNet cannot overlap; Azure rejects that already.
        if ($a.VNet -eq $b.VNet -and $a.SubscriptionId -eq $b.SubscriptionId -and $a.ResourceGroup -eq $b.ResourceGroup) { continue }
        if (Test-RangeOverlap -A $a -B $b) {
            [pscustomobject]@{
                VNetA         = $a.VNet
                CidrA         = $a.Cidr
                SubscriptionA = $a.SubscriptionId
                VNetB         = $b.VNet
                CidrB         = $b.Cidr
                SubscriptionB = $b.SubscriptionId
            }
        }
    }
}

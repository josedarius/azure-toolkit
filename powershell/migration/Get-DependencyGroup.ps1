<#
.SYNOPSIS
    Groups servers that talk to each other, from an Azure Migrate dependency export, so they can move in the same wave.

.DESCRIPTION
    Reads the CSV that Azure Migrate's dependency analysis exports (one row per connection)
    and finds the groups of servers that are connected to each other, directly or through
    other servers. Servers in one group should migrate together, or the connections between
    them will cross the datacentre link for as long as the migration lasts.

    Shared infrastructure (domain controllers, DNS, monitoring, backup) talks to everything
    and would join the whole estate into one group. Leave it out with -ExcludeServer, and
    ignore its well-known ports with -IgnorePort.

    Read-only. Works on the exported file; no Azure access needed.

.PARAMETER Path
    Path to the exported dependency CSV.

.PARAMETER SourceColumn
    Column with the source server name.

.PARAMETER TargetColumn
    Column with the destination server name.

.PARAMETER PortColumn
    Column with the destination port.

.PARAMETER ExcludeServer
    Servers to leave out, such as domain controllers and monitoring servers. Wildcards allowed.

.PARAMETER IgnorePort
    Destination ports to ignore, such as 53 (DNS), 88 (Kerberos) and 389 (LDAP).

.EXAMPLE
    ./Get-DependencyGroup.ps1 -Path ./dependencies.csv | Format-Table

.EXAMPLE
    ./Get-DependencyGroup.ps1 -Path ./dependencies.csv -ExcludeServer 'dc*', 'mon01' -IgnorePort 53, 88, 389, 445 |
        Export-Csv ./groups.csv -NoTypeInformation

.NOTES
    Author: Darius James
    Blog post: https://cloudwithdarius.de/blog/migration-discovery-and-assessment/
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string] $Path,

    [string] $SourceColumn = 'Source server name',

    [string] $TargetColumn = 'Destination server name',

    [string] $PortColumn = 'Destination port',

    [string[]] $ExcludeServer = @(),

    [int[]] $IgnorePort = @()
)

$ErrorActionPreference = 'Stop'

$rows = @(Import-Csv -Path $Path)
if ($rows.Count -eq 0) {
    Write-Warning "No connections in $Path."
    return
}
foreach ($column in $SourceColumn, $TargetColumn) {
    if ($rows[0].PSObject.Properties.Name -notcontains $column) {
        throw "Column '$column' not found in $Path. Columns are: $($rows[0].PSObject.Properties.Name -join ', ')"
    }
}

function Test-Excluded([string] $Name, [string[]] $Pattern) {
    foreach ($p in $Pattern) { if ($Name -like $p) { return $true } }
    return $false
}

# Union-find: every server starts in its own set; each connection merges two sets.
$parent = @{}
function Find-Root([string] $Name) {
    while ($parent[$Name] -ne $Name) {
        $parent[$Name] = $parent[$parent[$Name]]   # path halving keeps lookups short
        $Name = $parent[$Name]
    }
    $Name
}

$connections = [System.Collections.Generic.List[object]]::new()
foreach ($row in $rows) {
    $source = ([string]$row.$SourceColumn).Trim().ToLowerInvariant()
    $target = ([string]$row.$TargetColumn).Trim().ToLowerInvariant()
    if (-not $source -or -not $target -or $source -eq $target) { continue }
    if ((Test-Excluded $source $ExcludeServer) -or (Test-Excluded $target $ExcludeServer)) { continue }
    if ($IgnorePort.Count -and $row.PSObject.Properties.Name -contains $PortColumn) {
        $port = 0
        if ([int]::TryParse([string]$row.$PortColumn, [ref]$port) -and $IgnorePort -contains $port) { continue }
    }

    foreach ($s in $source, $target) { if (-not $parent.ContainsKey($s)) { $parent[$s] = $s } }
    $a = Find-Root $source
    $b = Find-Root $target
    if ($a -ne $b) { $parent[$b] = $a }
    $connections.Add([pscustomobject]@{ Source = $source; Target = $target })
}

if ($parent.Count -eq 0) {
    Write-Warning 'Every connection was excluded or ignored. Check -ExcludeServer and -IgnorePort.'
    return
}

$members = @{}
foreach ($server in @($parent.Keys)) {
    $root = Find-Root $server
    if (-not $members.ContainsKey($root)) { $members[$root] = [System.Collections.Generic.List[string]]::new() }
    $members[$root].Add($server)
}

$groups = $members.Values | ForEach-Object {
    $set = [System.Collections.Generic.HashSet[string]]::new([string[]]$_)
    $links = @($connections | Where-Object { $set.Contains($_.Source) } | ForEach-Object { "$($_.Source)>$($_.Target)" } | Sort-Object -Unique)
    [pscustomobject]@{
        Servers     = $_.Count
        Connections = $links.Count
        Members     = (@($_) | Sort-Object) -join ', '
    }
} | Sort-Object @{ e = 'Servers'; Descending = $true }, Members

$i = 0
foreach ($g in $groups) {
    $i++
    [pscustomobject]@{
        Group       = 'G{0:D3}' -f $i
        Servers     = $g.Servers
        Connections = $g.Connections
        Members     = $g.Members
    }
}

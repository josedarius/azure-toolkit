<#
.SYNOPSIS
    Checks whether Private Endpoint names resolve to private IP addresses.

.DESCRIPTION
    Resolves each name against the default resolver, or against a specific DNS server,
    and flags any answer that is not in an RFC 1918 range. A public answer for a service
    that has a Private Endpoint almost always means a DNS problem: a missing zone link,
    a spoke using the wrong DNS server, or an on-premises forwarder pointing at the
    wrong place.

    Run it from every place that needs to reach the service: a spoke VM, an on-premises
    server and a build agent. If the answers differ, you have found the problem.

    Uses Resolve-DnsName, so it needs Windows (Windows PowerShell 5.1 or PowerShell 7).

.PARAMETER Name
    One or more fully qualified names, for example mystorage.blob.core.windows.net.
    Accepts pipeline input.

.PARAMETER Server
    Optional DNS server to query, for example the inbound endpoint IP of a
    DNS Private Resolver.

.EXAMPLE
    ./Test-PrivateEndpointDns.ps1 -Name stdemo01.blob.core.windows.net, kv-demo.vault.azure.net

.EXAMPLE
    Get-Content ./endpoints.txt | ./Test-PrivateEndpointDns.ps1 -Server 10.0.5.4 |
        Where-Object { -not $_.Private }

.NOTES
    Author: Darius James
    Blog post: https://cloudwithdarius.de/blog/private-endpoints-dns-at-scale/
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, ValueFromPipeline)]
    [ValidateNotNullOrEmpty()]
    [string[]] $Name,

    [string] $Server
)

begin {
    $privateRange = '^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.)'
}

process {
    foreach ($n in $Name) {
        $query = @{ Name = $n; Type = 'A'; DnsOnly = $true; ErrorAction = 'Stop' }
        if ($Server) { $query.Server = $Server }

        try {
            $answers = Resolve-DnsName @query
            $cname = ($answers | Where-Object { $_.Type -eq 'CNAME' } | Select-Object -Last 1).NameHost
            $ips = @($answers | Where-Object { $_.Type -eq 'A' } | ForEach-Object { $_.IPAddress })

            [pscustomobject]@{
                Name      = $n
                CName     = $cname
                Address   = $ips -join ', '
                Private   = ($ips.Count -gt 0) -and -not ($ips | Where-Object { $_ -notmatch $privateRange })
                Server    = if ($Server) { $Server } else { 'default' }
                Error     = $null
            }
        }
        catch {
            [pscustomobject]@{
                Name      = $n
                CName     = $null
                Address   = $null
                Private   = $false
                Server    = if ($Server) { $Server } else { 'default' }
                Error     = $_.Exception.Message
            }
        }
    }
}

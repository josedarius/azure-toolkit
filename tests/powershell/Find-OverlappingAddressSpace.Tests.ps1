BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/networking/Find-OverlappingAddressSpace.ps1'

    if (-not (Get-Command Search-AzGraph -ErrorAction SilentlyContinue)) {
        function global:Search-AzGraph { param($Query, $First, $SkipToken, $ManagementGroup) }
    }
}

Describe 'Find-OverlappingAddressSpace' {
    BeforeEach {
        Mock Search-AzGraph {
            [pscustomobject]@{
                Data      = @(
                    [pscustomobject]@{ vnet = 'vnet-hub'; resourceGroup = 'rg-net'; subscriptionId = 's1'; prefix = '10.0.0.0/22' }
                    [pscustomobject]@{ vnet = 'vnet-app1'; resourceGroup = 'rg-app1'; subscriptionId = 's2'; prefix = '10.10.0.0/24' }
                    [pscustomobject]@{ vnet = 'vnet-app2'; resourceGroup = 'rg-app2'; subscriptionId = 's3'; prefix = '10.10.0.128/25' }
                    [pscustomobject]@{ vnet = 'vnet-app3'; resourceGroup = 'rg-app3'; subscriptionId = 's3'; prefix = '10.20.0.0/24' }
                    [pscustomobject]@{ vnet = 'vnet-app3'; resourceGroup = 'rg-app3'; subscriptionId = 's3'; prefix = 'fd00:db8::/64' }
                )
                SkipToken = $null
            }
        }
    }

    It 'reports a pair of networks whose ranges overlap' {
        $r = @(& $sut)

        $r | Should -HaveCount 1
        $r[0].VNetA | Should -Be 'vnet-app1'
        $r[0].VNetB | Should -Be 'vnet-app2'
    }

    It 'ignores IPv6 prefixes' {
        { & $sut } | Should -Not -Throw
    }

    It 'checks a planned range against existing networks' {
        $r = @(& $sut -Candidate '10.0.2.0/24')

        $r | Should -HaveCount 1
        $r[0].VNet | Should -Be 'vnet-hub'
    }

    It 'returns nothing for a free range' {
        & $sut -Candidate '10.40.0.0/22' | Should -BeNullOrEmpty
    }

    It 'treats adjacent ranges as not overlapping' {
        & $sut -Candidate '10.10.1.0/24' | Should -BeNullOrEmpty
    }

    It 'rejects a candidate that is not a CIDR range' {
        { & $sut -Candidate '10.0.0.0' } | Should -Throw
    }
}

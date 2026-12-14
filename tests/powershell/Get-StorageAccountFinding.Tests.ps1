BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/security/Get-StorageAccountFinding.ps1'

    if (-not (Get-Command Search-AzGraph -ErrorAction SilentlyContinue)) {
        function global:Search-AzGraph { param($Query, $First, $SkipToken, $ManagementGroup) }
    }
}

Describe 'Get-StorageAccountFinding' {
    BeforeEach {
        Mock Search-AzGraph {
            [pscustomobject]@{
                Data      = @(
                    # Locked down: private only, Entra ID only, TLS 1.2, HTTPS only
                    [pscustomobject]@{ name = 'stgood'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'
                        publicNetworkAccess = 'Disabled'; defaultAction = 'Deny'; allowSharedKeyAccess = $false
                        minimumTlsVersion = 'TLS1_2'; allowBlobPublicAccess = $false; supportsHttpsTrafficOnly = $true }
                    # Everything wrong
                    [pscustomobject]@{ name = 'stbad'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'
                        publicNetworkAccess = 'Enabled'; defaultAction = 'Allow'; allowSharedKeyAccess = $true
                        minimumTlsVersion = 'TLS1_0'; allowBlobPublicAccess = $true; supportsHttpsTrafficOnly = $false }
                    # Old account: properties never set
                    [pscustomobject]@{ name = 'stold'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'
                        publicNetworkAccess = ''; defaultAction = 'Allow'; allowSharedKeyAccess = $null
                        minimumTlsVersion = ''; allowBlobPublicAccess = $null; supportsHttpsTrafficOnly = $true }
                    # Public endpoint on, but firewall denies by default
                    [pscustomobject]@{ name = 'stfirewalled'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'
                        publicNetworkAccess = 'Enabled'; defaultAction = 'Deny'; allowSharedKeyAccess = $false
                        minimumTlsVersion = 'TLS1_2'; allowBlobPublicAccess = $false; supportsHttpsTrafficOnly = $true }
                )
                SkipToken = $null
            }
        }
    }

    It 'reports no findings for a locked-down account' {
        ((& $sut) | Where-Object Name -eq 'stgood').FindingCount | Should -Be 0
    }

    It 'reports every finding for a badly configured account' {
        $r = (& $sut) | Where-Object Name -eq 'stbad'

        $r.Findings | Should -Be 'OpenNetwork, SharedKey, OldTls, AnonymousBlob, HttpAllowed'
    }

    It 'treats unset properties as their insecure defaults' {
        $r = (& $sut) | Where-Object Name -eq 'stold'

        $r.Findings | Should -Be 'OpenNetwork, SharedKey, OldTls'
    }

    It 'does not flag a public endpoint whose firewall denies by default' {
        ((& $sut) | Where-Object Name -eq 'stfirewalled').FindingCount | Should -Be 0
    }

    It 'returns only accounts with findings when asked' {
        (& $sut -FindingsOnly).Name | Should -Be @('stbad', 'stold')
    }
}

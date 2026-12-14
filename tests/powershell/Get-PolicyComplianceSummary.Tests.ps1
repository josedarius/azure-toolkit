BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/governance/Get-PolicyComplianceSummary.ps1'

    if (-not (Get-Command Search-AzGraph -ErrorAction SilentlyContinue)) {
        function global:Search-AzGraph { param($Query, $First, $SkipToken, $ManagementGroup) }
    }
}

Describe 'Get-PolicyComplianceSummary' {
    BeforeEach {
        Mock Search-AzGraph {
            [pscustomobject]@{
                Data      = @(
                    [pscustomobject]@{ assignmentId = '/a/lz'; assignmentName = 'lz-baseline'; rule = 'storage-tls12'; definition = 'fe83'; Compliant = 3; NonCompliant = 1 }
                    [pscustomobject]@{ assignmentId = '/a/lz'; assignmentName = 'lz-baseline'; rule = 'inherit-tag-owner'; definition = 'ea3f'; Compliant = 10; NonCompliant = 30 }
                    [pscustomobject]@{ assignmentId = '/a/lz'; assignmentName = 'lz-baseline'; rule = 'allowed-locations'; definition = 'e569'; Compliant = 40; NonCompliant = 0 }
                    [pscustomobject]@{ assignmentId = '/a/single'; assignmentName = 'deny-public-ip'; rule = ''; definition = '83a8'; Compliant = 0; NonCompliant = 0 }
                )
                SkipToken = $null
            }
        }
    }

    It 'puts the rules with the most non-compliant resources first' {
        (& $sut)[0].Rule | Should -Be 'inherit-tag-owner'
    }

    It 'calculates the compliance percentage' {
        ((& $sut) | Where-Object Rule -eq 'storage-tls12').Percent | Should -Be 75
    }

    It 'shows the definition for single policy assignments' {
        ((& $sut) | Where-Object Assignment -eq 'deny-public-ip').Rule | Should -Be '83a8'
    }

    It 'treats a rule with no results as fully compliant' {
        ((& $sut) | Where-Object Assignment -eq 'deny-public-ip').Percent | Should -Be 100
    }

    It 'returns only non-compliant rules when asked' {
        (& $sut -NonCompliantOnly).Rule | Should -Be @('inherit-tag-owner', 'storage-tls12')
    }

    It 'filters by assignment name' {
        @(& $sut -AssignmentName '*baseline*').Count | Should -Be 3
    }

    It 'passes the management group to Resource Graph' {
        & $sut -ManagementGroup myorg | Out-Null
        Should -Invoke Search-AzGraph -ParameterFilter { $ManagementGroup -eq 'myorg' }
    }
}

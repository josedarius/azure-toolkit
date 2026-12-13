BeforeAll {
    $script:untagged = Join-Path $PSScriptRoot '../../powershell/governance/Get-UntaggedResourceGroup.ps1'
    $script:orphans = Join-Path $PSScriptRoot '../../powershell/finops/Get-OrphanedResource.ps1'

    # Az.ResourceGraph is not installed on the CI runner. A stub lets Pester mock it.
    if (-not (Get-Command Search-AzGraph -ErrorAction SilentlyContinue)) {
        function global:Search-AzGraph {
            param($Query, $First, $SkipToken, $ManagementGroup)
        }
    }
}

Describe 'Get-UntaggedResourceGroup' {
    It 'reports which required tags are missing' {
        Mock Search-AzGraph {
            [pscustomobject]@{
                Data      = @(
                    [pscustomobject]@{
                        subscriptionId = 'sub-1'; resourceGroup = 'rg-app'; location = 'westeurope'
                        tags           = [pscustomobject]@{ Owner = 'team-app@example.com' }
                    }
                )
                SkipToken = $null
            }
        }

        $r = & $untagged

        $r.ResourceGroup | Should -Be 'rg-app'
        $r.MissingTags | Should -Be 'CostCenter, Environment'
    }

    It 'builds a query condition for every required tag' {
        Mock Search-AzGraph { [pscustomobject]@{ Data = @(); SkipToken = $null } }

        & $untagged -RequiredTag 'Owner', 'Application' | Out-Null

        Should -Invoke Search-AzGraph -Times 1 -ParameterFilter {
            $Query -match "tags\['Owner'\]" -and $Query -match "tags\['Application'\]"
        }
    }

    It 'limits the query to a management group when one is given' {
        Mock Search-AzGraph { [pscustomobject]@{ Data = @(); SkipToken = $null } }

        & $untagged -ManagementGroup 'landingzones' | Out-Null

        Should -Invoke Search-AzGraph -Times 1 -ParameterFilter { $ManagementGroup -eq 'landingzones' }
    }
}

Describe 'Get-OrphanedResource' {
    It 'follows the skip token until every page is read' {
        Mock Search-AzGraph -ParameterFilter { -not $SkipToken } {
            [pscustomobject]@{
                Data      = @([pscustomobject]@{ name = 'disk-1'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'; detail = 'Premium_LRS 128 GB'; id = '/x/disk-1' })
                SkipToken = 'next'
            }
        }
        Mock Search-AzGraph -ParameterFilter { $SkipToken -eq 'next' } {
            [pscustomobject]@{
                Data      = @([pscustomobject]@{ name = 'disk-2'; resourceGroup = 'rg'; subscriptionId = 's'; location = 'westeurope'; detail = 'Standard_LRS 32 GB'; id = '/x/disk-2' })
                SkipToken = $null
            }
        }

        $r = & $orphans -Type Disk

        $r | Should -HaveCount 2
        $r.Name | Should -Be @('disk-1', 'disk-2')
        $r.Kind | Select-Object -Unique | Should -Be 'Disk'
    }

    It 'runs one query per requested type' {
        Mock Search-AzGraph { [pscustomobject]@{ Data = @(); SkipToken = $null } }

        & $orphans -Type PublicIp, Nsg | Out-Null

        Should -Invoke Search-AzGraph -Times 1 -ParameterFilter { $Query -match 'publicipaddresses' }
        Should -Invoke Search-AzGraph -Times 1 -ParameterFilter { $Query -match 'networksecuritygroups' }
        Should -Invoke Search-AzGraph -Times 0 -ParameterFilter { $Query -match 'compute/disks' }
    }
}

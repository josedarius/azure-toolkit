BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/finops/Get-CostBreakdown.ps1'

    if (-not (Get-Command Get-AzContext -ErrorAction SilentlyContinue)) {
        function global:Get-AzContext { }
    }
    if (-not (Get-Command Invoke-AzRestMethod -ErrorAction SilentlyContinue)) {
        function global:Invoke-AzRestMethod { param($Uri, $Method, $Payload) }
    }

    function script:New-CostResponse {
        param([string[]] $Columns, [object[]] $Rows, [string] $NextLink, [int] $StatusCode = 200)
        [pscustomobject]@{
            StatusCode = $StatusCode
            Headers    = @()
            Content    = @{
                properties = @{
                    nextLink = $NextLink
                    columns  = @($Columns | ForEach-Object { @{ name = $_; type = 'String' } })
                    rows     = $Rows
                }
            } | ConvertTo-Json -Depth 6
        }
    }
}

Describe 'Get-CostBreakdown' {
    BeforeEach {
        Mock Get-AzContext {
            [pscustomobject]@{
                Subscription = [pscustomobject]@{ Id = '00000000-0000-0000-0000-000000000001' }
                Environment  = [pscustomobject]@{ ResourceManagerUrl = 'https://management.example/' }
            }
        }
    }

    Context 'grouped by resource group' {
        BeforeEach {
            Mock Invoke-AzRestMethod {
                New-CostResponse -Columns 'Cost', 'ResourceGroupName', 'Currency' -Rows @(
                    , @(25.5, 'rg-small', 'EUR')
                    , @(74.5, 'rg-big', 'EUR')
                )
            }
        }

        It 'sorts by cost, highest first' {
            (& $sut).Group | Should -Be @('rg-big', 'rg-small')
        }

        It 'calculates each group''s share of the total' {
            ((& $sut) | Where-Object Group -eq 'rg-big').Share | Should -Be 74.5
        }

        It 'queries the subscription of the current context' {
            & $sut | Out-Null
            Should -Invoke Invoke-AzRestMethod -ParameterFilter {
                $Uri -eq 'https://management.example/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.CostManagement/query?api-version=2023-11-01'
            }
        }

        It 'limits the scope to a resource group when asked' {
            & $sut -ResourceGroupName rg-app | Out-Null
            Should -Invoke Invoke-AzRestMethod -ParameterFilter { $Uri -like '*/resourceGroups/rg-app/providers/*' }
        }
    }

    Context 'grouped by tag' {
        BeforeEach {
            Mock Invoke-AzRestMethod {
                New-CostResponse -Columns 'Cost', 'TagKey', 'TagValue', 'Currency' -Rows @(
                    , @(40, 'costcenter', 'cc-100', 'EUR')
                    , @(35, '', '', 'EUR')
                    , @(25, '', $null, 'EUR')
                )
            }
        }

        It 'reports spend without the tag as (untagged), summed' {
            ((& $sut -TagName CostCenter) | Where-Object Group -eq '(untagged)').Cost | Should -Be 60
        }

        It 'sends a TagKey grouping' {
            & $sut -TagName CostCenter | Out-Null
            Should -Invoke Invoke-AzRestMethod -ParameterFilter { $Payload -match '"TagKey"' -and $Payload -match '"CostCenter"' }
        }
    }

    It 'follows nextLink until every page is read' {
        Mock Invoke-AzRestMethod -ParameterFilter { $Uri -notlike '*page2*' } {
            New-CostResponse -Columns 'Cost', 'ResourceGroupName', 'Currency' -Rows @(, @(10, 'rg-a', 'EUR')) -NextLink 'https://management.example/page2'
        }
        Mock Invoke-AzRestMethod -ParameterFilter { $Uri -like '*page2*' } {
            New-CostResponse -Columns 'Cost', 'ResourceGroupName', 'Currency' -Rows @(, @(5, 'rg-b', 'EUR'))
        }

        (& $sut).Group | Should -Be @('rg-a', 'rg-b')
    }

    It 'throws on an error response' {
        Mock Invoke-AzRestMethod { [pscustomobject]@{ StatusCode = 403; Headers = @(); Content = '{"error":{"code":"AuthorizationFailed"}}' } }

        { & $sut } | Should -Throw '*HTTP 403*'
    }
}

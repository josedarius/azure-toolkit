BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/governance/Show-AzureHierarchy.ps1'

    if (-not (Get-Command Get-AzManagementGroup -ErrorAction SilentlyContinue)) {
        function global:Get-AzManagementGroup { param($GroupName, [switch] $Expand, [switch] $Recurse) }
    }
    if (-not (Get-Command Get-AzContext -ErrorAction SilentlyContinue)) {
        function global:Get-AzContext { }
    }

    function script:New-Mg($Name, $Children) {
        [pscustomobject]@{ Type = 'Microsoft.Management/managementGroups'; DisplayName = $Name; Name = $Name.ToLower(); Children = $Children }
    }
    function script:New-Sub($Name) {
        [pscustomobject]@{ Type = '/subscriptions'; DisplayName = $Name; Name = "id-$Name"; Children = $null }
    }
}

Describe 'Show-AzureHierarchy' {
    BeforeEach {
        $tree = New-Mg 'Tenant Root Group' @(
            (New-Mg 'Platform' @((New-Mg 'Connectivity' @(New-Sub 'sub-connectivity')))),
            (New-Mg 'Landing Zones' @((New-Sub 'sub-app-prod'), (New-Sub 'sub-app-dev')))
        )
        Mock Get-AzContext { [pscustomobject]@{ Tenant = [pscustomobject]@{ Id = 'tenant-id' } } }
        Mock Get-AzManagementGroup { $tree }
    }

    It 'starts from the tenant root group by default' {
        & $sut | Out-Null

        Should -Invoke Get-AzManagementGroup -Times 1 -ParameterFilter { $GroupName -eq 'tenant-id' }
    }

    It 'returns one object per node with its full path' {
        $r = & $sut -AsObject

        $r | Should -HaveCount 7
        ($r | Where-Object Name -eq 'id-sub-connectivity').Path | Should -Be 'Tenant Root Group/Platform/Connectivity/sub-connectivity'
        ($r | Where-Object Name -eq 'id-sub-connectivity').Depth | Should -Be 3
        ($r | Where-Object Type -eq 'Subscription') | Should -HaveCount 3
    }

    It 'sorts management groups before subscriptions, then by name' {
        $r = & $sut -AsObject

        ($r | Where-Object Depth -eq 1).DisplayName | Should -Be @('Landing Zones', 'Platform')
        ($r | Where-Object Depth -eq 2 | Where-Object Path -like '*Landing Zones*').DisplayName | Should -Be @('sub-app-dev', 'sub-app-prod')
    }

    It 'draws a tree with the right connectors' {
        $lines = & $sut

        $lines[0] | Should -Be 'Tenant Root Group (mg)'
        $lines[1] | Should -Be '├── Landing Zones (mg)'
        $lines[-1] | Should -Be '        └── sub-connectivity (sub)'
    }
}

BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/identity/Get-PrivilegedRoleAssignment.ps1'

    if (-not (Get-Command Get-AzRoleAssignment -ErrorAction SilentlyContinue)) {
        function global:Get-AzRoleAssignment { param($Scope) }
    }
    if (-not (Get-Command Get-AzContext -ErrorAction SilentlyContinue)) {
        function global:Get-AzContext { }
    }
}

Describe 'Get-PrivilegedRoleAssignment' {
    BeforeEach {
        $sub = '/subscriptions/00000000-0000-0000-0000-000000000001'
        Mock Get-AzContext { [pscustomobject]@{ Subscription = [pscustomobject]@{ Id = '00000000-0000-0000-0000-000000000001' } } }
        Mock Get-AzRoleAssignment {
            [pscustomobject]@{ RoleDefinitionName = 'Owner'; DisplayName = 'Platform Admins'; SignInName = $null; ObjectType = 'Group'; ObjectId = 'g1'; Scope = $sub }
            [pscustomobject]@{ RoleDefinitionName = 'Owner'; DisplayName = 'A User'; SignInName = 'a.user@example.com'; ObjectType = 'User'; ObjectId = 'u1'; Scope = $sub }
            [pscustomobject]@{ RoleDefinitionName = 'Contributor'; DisplayName = 'Guest'; SignInName = 'guest_example.org#EXT#@tenant.onmicrosoft.com'; ObjectType = 'User'; ObjectId = 'u2'; Scope = "$sub/resourceGroups/rg-app" }
            [pscustomobject]@{ RoleDefinitionName = 'User Access Administrator'; DisplayName = $null; SignInName = $null; ObjectType = 'Unknown'; ObjectId = 'x1'; Scope = $sub }
            [pscustomobject]@{ RoleDefinitionName = 'Reader'; DisplayName = 'Everyone'; SignInName = $null; ObjectType = 'Group'; ObjectId = 'g2'; Scope = $sub }
        }
    }

    It 'uses the current subscription when no scope is given' {
        & $sut | Out-Null

        Should -Invoke Get-AzRoleAssignment -Times 1 -ParameterFilter { $Scope -eq $sub }
    }

    It 'ignores roles that are not privileged' {
        $r = & $sut

        $r.Role | Should -Not -Contain 'Reader'
        $r | Should -HaveCount 4
    }

    It 'flags direct user, guest and orphaned assignments' {
        $r = & $sut

        ($r | Where-Object ObjectId -eq 'g1').Finding | Should -BeNullOrEmpty
        ($r | Where-Object ObjectId -eq 'u1').Finding | Should -Be 'DirectUser'
        ($r | Where-Object ObjectId -eq 'u2').Finding | Should -Be 'DirectUser, Guest'
        ($r | Where-Object ObjectId -eq 'x1').Finding | Should -Be 'Orphaned'
    }

    It 'tells assignments at the requested scope apart from those above or below it' {
        $r = & $sut

        ($r | Where-Object ObjectId -eq 'u2').AtScope | Should -BeFalse
        ($r | Where-Object ObjectId -eq 'u1').AtScope | Should -BeTrue
    }

    It 'returns only assignments with findings when asked' {
        $r = & $sut -FindingsOnly

        $r | Should -HaveCount 3
        $r.ObjectId | Should -Not -Contain 'g1'
    }
}

BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/governance/Start-TagRemediation.ps1'

    if (-not (Get-Command Get-AzPolicyAssignment -ErrorAction SilentlyContinue)) {
        function global:Get-AzPolicyAssignment { param($Scope) }
    }
    if (-not (Get-Command Start-AzPolicyRemediation -ErrorAction SilentlyContinue)) {
        function global:Start-AzPolicyRemediation { param($Name, $PolicyAssignmentId, $ManagementGroupName) }
    }
}

Describe 'Start-TagRemediation' {
    BeforeEach {
        Mock Get-AzPolicyAssignment {
            [pscustomobject]@{ Name = 'inh-owner'; Id = '/mg/inh-owner' }
            [pscustomobject]@{ Name = 'inh-costcenter'; Id = '/mg/inh-costcenter' }
            [pscustomobject]@{ Name = 'req-rg-owner'; Id = '/mg/req-rg-owner' }
        }
        Mock Start-AzPolicyRemediation { [pscustomobject]@{ Name = $Name; ProvisioningState = 'Accepted'; PolicyAssignmentId = $PolicyAssignmentId } }
    }

    It 'starts one remediation per matching inheritance assignment' {
        & $sut -ManagementGroupName 'landingzones' -Confirm:$false | Out-Null

        Should -Invoke Start-AzPolicyRemediation -Times 2 -Exactly
        Should -Invoke Start-AzPolicyRemediation -Times 0 -ParameterFilter { $PolicyAssignmentId -eq '/mg/req-rg-owner' }
    }

    It 'does not start anything with -WhatIf' {
        & $sut -ManagementGroupName 'landingzones' -WhatIf | Out-Null

        Should -Invoke Start-AzPolicyRemediation -Times 0 -Exactly
    }

    It 'warns and stops when nothing matches' {
        $r = & $sut -ManagementGroupName 'landingzones' -AssignmentNameLike 'nothing-*' -WarningVariable w -WarningAction SilentlyContinue

        $r | Should -BeNullOrEmpty
        $w | Should -Not -BeNullOrEmpty
        Should -Invoke Start-AzPolicyRemediation -Times 0 -Exactly
    }
}

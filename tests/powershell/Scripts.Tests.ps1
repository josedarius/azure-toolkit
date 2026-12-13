#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

BeforeDiscovery {
    $root = Resolve-Path (Join-Path $PSScriptRoot '../../powershell')
    $scripts = Get-ChildItem -Path $root -Filter '*.ps1' -Recurse | ForEach-Object {
        @{ Name = $_.Name; Path = $_.FullName }
    }
}

Describe 'Every script in powershell/' {
    It '<Name> parses without errors' -ForEach $scripts {
        $errors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$errors) | Out-Null
        $errors | Should -BeNullOrEmpty
    }

    It '<Name> has a synopsis, a description and an example' -ForEach $scripts {
        $help = Get-Help $Path -Full
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Description | Should -Not -BeNullOrEmpty
        $help.Examples | Should -Not -BeNullOrEmpty
    }
}

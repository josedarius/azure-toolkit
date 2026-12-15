BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/migration/Get-DependencyGroup.ps1'

    function script:New-DependencyCsv {
        param([object[]] $Rows)
        $file = Join-Path $TestDrive "deps-$([guid]::NewGuid()).csv"
        $Rows | ForEach-Object {
            [pscustomobject]@{ 'Source server name' = $_[0]; 'Destination server name' = $_[1]; 'Destination port' = $_[2] }
        } | Export-Csv -Path $file -NoTypeInformation
        $file
    }
}

Describe 'Get-DependencyGroup' {
    It 'puts servers that talk to each other in one group, even through a third server' {
        $csv = New-DependencyCsv @(
            , @('web01', 'app01', 443)
            , @('app01', 'sql01', 1433)
            , @('hr01', 'hrdb01', 1433)
        )
        $groups = @(& $sut -Path $csv)

        $groups.Count | Should -Be 2
        $groups[0].Members | Should -Be 'app01, sql01, web01'
        $groups[1].Members | Should -Be 'hr01, hrdb01'
    }

    It 'treats server names case-insensitively' {
        $csv = New-DependencyCsv @(
            , @('WEB01', 'app01', 443)
            , @('web01', 'APP01', 80)
        )
        @(& $sut -Path $csv).Count | Should -Be 1
    }

    It 'keeps shared infrastructure from joining everything into one group' {
        $csv = New-DependencyCsv @(
            , @('web01', 'dc01', 389)
            , @('hr01', 'dc01', 389)
        )
        @(& $sut -Path $csv).Count | Should -Be 1
        @(& $sut -Path $csv -ExcludeServer 'dc*').Count | Should -Be 0
    }

    It 'ignores connections on the given ports' {
        $csv = New-DependencyCsv @(
            , @('web01', 'app01', 443)
            , @('app01', 'dns01', 53)
        )
        (& $sut -Path $csv -IgnorePort 53).Members | Should -Be 'app01, web01'
    }

    It 'counts unique connections per group' {
        $csv = New-DependencyCsv @(
            , @('web01', 'app01', 443)
            , @('web01', 'app01', 443)
            , @('app01', 'sql01', 1433)
        )
        (& $sut -Path $csv).Connections | Should -Be 2
    }

    It 'fails clearly when a column is missing' {
        $file = Join-Path $TestDrive 'bad.csv'
        [pscustomobject]@{ From = 'a'; To = 'b' } | Export-Csv $file -NoTypeInformation
        { & $sut -Path $file } | Should -Throw "*Column 'Source server name' not found*"
    }
}

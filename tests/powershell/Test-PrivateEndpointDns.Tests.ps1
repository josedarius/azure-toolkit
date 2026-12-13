BeforeAll {
    $script:sut = Join-Path $PSScriptRoot '../../powershell/networking/Test-PrivateEndpointDns.ps1'

    # Resolve-DnsName only exists on Windows. Provide a stub elsewhere so it can be mocked.
    if (-not (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue)) {
        function global:Resolve-DnsName {
            param($Name, $Type, $Server, [switch] $DnsOnly)
        }
    }
}

Describe 'Test-PrivateEndpointDns' {
    It 'marks a name as private when every A record is in an RFC 1918 range' {
        Mock Resolve-DnsName {
            [pscustomobject]@{ Type = 'CNAME'; NameHost = 'st01.privatelink.blob.core.windows.net' }
            [pscustomobject]@{ Type = 'A'; IPAddress = '10.30.4.5' }
        }

        $r = & $sut -Name 'st01.blob.core.windows.net'

        $r.Private | Should -BeTrue
        $r.Address | Should -Be '10.30.4.5'
        $r.CName | Should -Be 'st01.privatelink.blob.core.windows.net'
    }

    It 'marks a name as public when it resolves to a public address' {
        Mock Resolve-DnsName {
            [pscustomobject]@{ Type = 'A'; IPAddress = '20.60.1.10' }
        }

        (& $sut -Name 'st01.blob.core.windows.net').Private | Should -BeFalse
    }

    It 'passes the DNS server through when one is given' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'A'; IPAddress = '172.16.0.4' } }

        $r = & $sut -Name 'kv.vault.azure.net' -Server '10.0.5.4'

        Should -Invoke Resolve-DnsName -Times 1 -ParameterFilter { $Server -eq '10.0.5.4' }
        $r.Server | Should -Be '10.0.5.4'
    }

    It 'returns the error instead of throwing when resolution fails' {
        Mock Resolve-DnsName { throw 'DNS name does not exist' }

        $r = & $sut -Name 'missing.example.com'

        $r.Private | Should -BeFalse
        $r.Error | Should -Match 'does not exist'
    }

    It 'accepts names from the pipeline' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'A'; IPAddress = '192.168.1.10' } }

        $r = 'a.example.com', 'b.example.com' | & $sut

        $r | Should -HaveCount 2
    }
}

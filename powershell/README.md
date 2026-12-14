# PowerShell

Scripts for PowerShell 7 and the Az modules. Run any of them with `-?` or `Get-Help <script> -Full` for parameters and examples.

| Script | Needs | Permissions |
| --- | --- | --- |
| `networking/Find-OverlappingAddressSpace.ps1` | Az.ResourceGraph | Reader |
| `networking/Test-PrivateEndpointDns.ps1` | Windows (uses `Resolve-DnsName`) | None, it only queries DNS |
| `governance/Get-UntaggedResourceGroup.ps1` | Az.ResourceGraph | Reader |
| `governance/Show-AzureHierarchy.ps1` | Az.Resources | Management Group Reader |
| `governance/Start-TagRemediation.ps1` | Az.Resources, Az.PolicyInsights | Resource Policy Contributor |
| `finops/Get-OrphanedResource.ps1` | Az.ResourceGraph | Reader |
| `security/Get-StorageAccountFinding.ps1` | Az.ResourceGraph | Reader |
| `identity/Get-PrivilegedRoleAssignment.ps1` | Az.Resources | Reader, plus directory read for names |

Tests live in [`tests/powershell`](../tests/powershell) and run with Pester 5:

```powershell
Invoke-Pester ./tests/powershell -Output Detailed
```

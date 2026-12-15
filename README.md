# azure-toolkit

[![CI](https://github.com/josedarius/azure-toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/josedarius/azure-toolkit/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-0F6CBD.svg)](LICENSE)
[![Blog](https://img.shields.io/badge/blog-cloudwithdarius.de-FFB000.svg)](https://cloudwithdarius.de)

PowerShell, Bicep, Terraform and Python for building and running Azure platforms.
These are the scripts and templates behind the posts on [cloudwithdarius.de](https://cloudwithdarius.de),
cleaned up so you can use them in your own environment.

## What's inside

| Area | Path | What it does |
| --- | --- | --- |
| Networking | [`powershell/networking/Find-OverlappingAddressSpace.ps1`](powershell/networking/Find-OverlappingAddressSpace.ps1) | Finds VNets with overlapping IPv4 ranges, or checks a planned range before you use it |
| Networking | [`powershell/networking/Test-PrivateEndpointDns.ps1`](powershell/networking/Test-PrivateEndpointDns.ps1) | Checks that Private Endpoint names resolve to private IPs, from wherever you run it |
| Governance | [`powershell/governance/Get-UntaggedResourceGroup.ps1`](powershell/governance/Get-UntaggedResourceGroup.ps1) | Lists resource groups missing required tags, across every subscription |
| Governance | [`powershell/governance/Show-AzureHierarchy.ps1`](powershell/governance/Show-AzureHierarchy.ps1) | Prints the management group and subscription tree of a tenant |
| Governance | [`powershell/governance/Start-TagRemediation.ps1`](powershell/governance/Start-TagRemediation.ps1) | Starts remediation tasks for tag inheritance policies, with `-WhatIf` |
| Governance | [`powershell/governance/Get-PolicyComplianceSummary.ps1`](powershell/governance/Get-PolicyComplianceSummary.ps1) | Compliance by assignment and rule, worst first, to decide when to switch enforcement on |
| Identity | [`powershell/identity/Get-PrivilegedRoleAssignment.ps1`](powershell/identity/Get-PrivilegedRoleAssignment.ps1) | Standing Owner and admin access, with direct-user, guest and orphaned assignments flagged |
| FinOps | [`powershell/finops/Get-OrphanedResource.ps1`](powershell/finops/Get-OrphanedResource.ps1) | Finds unattached disks, unused public IPs, orphaned NICs and unassociated NSGs |
| FinOps | [`powershell/finops/Get-CostBreakdown.ps1`](powershell/finops/Get-CostBreakdown.ps1) | Month-to-date cost by resource group, service, region or tag, with untagged spend called out |
| Migration | [`powershell/migration/Get-DependencyGroup.ps1`](powershell/migration/Get-DependencyGroup.ps1) | Groups servers that talk to each other from an Azure Migrate dependency export, so they move in the same wave |
| Security | [`powershell/security/Get-StorageAccountFinding.ps1`](powershell/security/Get-StorageAccountFinding.ps1) | Flags storage accounts with open networks, shared keys, old TLS, anonymous blobs or HTTP |
| Networking | [`bicep/modules/private-dns-zones`](bicep/modules/private-dns-zones) | Central `privatelink.*` zones linked to the hub |
| Networking | [`bicep/modules/private-endpoint`](bicep/modules/private-endpoint) | Private Endpoint with a DNS zone group |
| Governance | [`bicep/governance/management-groups`](bicep/governance/management-groups) | Landing zone management group hierarchy, with optional subscription placement |
| Governance | [`bicep/governance/required-tags`](bicep/governance/required-tags) | Required tags on resource groups, inherited onto resources |
| Networking | [`terraform/modules/private-endpoint`](terraform/modules/private-endpoint) | Same Private Endpoint pattern for Terraform |
| Governance | [`terraform/governance/required-tags`](terraform/governance/required-tags) | Same tagging policy pattern for Terraform |
| FinOps | [`python/finops/untagged_resource_groups.py`](python/finops/untagged_resource_groups.py) | Untagged resource group report with the Azure SDK |

## House rules

Everything in this repository follows the same few rules:

- **Tested before it lands.** Every pull request runs PSScriptAnalyzer, Pester, `bicep build` and `bicep lint`,
  `terraform validate` and `tflint`, and `ruff` and `pytest`.
- **Read-only by default.** Anything that changes resources supports `-WhatIf`, or is a template you deploy on purpose.
- **No hard-coded environments.** Subscriptions, regions, names and tags are parameters.
- **Least privilege.** Each script says which permissions it needs, and asks for no more.

## Getting started

```powershell
git clone https://github.com/josedarius/azure-toolkit.git
cd azure-toolkit

# PowerShell 7 and the Az modules
Install-Module Az.Accounts, Az.ResourceGraph, Az.Resources, Az.PolicyInsights -Scope CurrentUser
Connect-AzAccount

./powershell/governance/Get-UntaggedResourceGroup.ps1 | Format-Table
```

Every script has full comment-based help:

```powershell
Get-Help ./powershell/finops/Get-OrphanedResource.ps1 -Full
```

## A word of caution

Read a script before you run it, and try it in a non-production subscription first. These scripts are
written carefully and tested, but your environment is not mine, and nothing replaces a review by someone
who knows it.

## Licence

[MIT](LICENSE) © Darius James

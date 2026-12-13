# Terraform

Modules for the `azurerm` provider (4.x).

| Module | Purpose |
| --- | --- |
| [`modules/private-endpoint`](modules/private-endpoint) | Private Endpoint with a DNS zone group pointing at a central `privatelink.*` zone |
| [`governance/required-tags`](governance/required-tags) | Required tags on resource groups, inherited onto resources by policy |

## Example

```hcl
module "blob_pe" {
  source = "github.com/josedarius/azure-toolkit//terraform/modules/private-endpoint"

  name                           = "pe-stdemo01-blob"
  resource_group_name            = azurerm_resource_group.app.name
  location                       = azurerm_resource_group.app.location
  subnet_id                      = azurerm_subnet.endpoints.id
  private_connection_resource_id = azurerm_storage_account.app.id
  subresource_name               = "blob"
  private_dns_zone_id            = var.blob_private_dns_zone_id
}

module "required_tags" {
  source = "github.com/josedarius/azure-toolkit//terraform/governance/required-tags"

  management_group_id = "/providers/Microsoft.Management/managementGroups/landingzones"
  enforce             = false
}
```

Pin a tag or commit in `source` (`?ref=...`) once releases are published, rather than tracking `main`.

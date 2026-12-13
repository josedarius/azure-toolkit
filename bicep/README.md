# Bicep

| Template | Scope | Purpose |
| --- | --- | --- |
| [`modules/private-dns-zones`](modules/private-dns-zones/main.bicep) | resource group | Central `privatelink.*` zones, each linked to the hub virtual network |
| [`modules/private-endpoint`](modules/private-endpoint/main.bicep) | resource group | Private Endpoint plus DNS zone group, so the A record is managed for you |
| [`governance/required-tags`](governance/required-tags/main.bicep) | management group | Deny resource groups without required tags, inherit tags onto resources |

## Example: storage account behind a Private Endpoint

```bicep
module blobPe 'modules/private-endpoint/main.bicep' = {
  name: 'pe-stdemo01-blob'
  params: {
    name: 'pe-stdemo01-blob'
    subnetId: endpointsSubnet.id
    privateLinkServiceId: storage.id
    groupId: 'blob'
    privateDnsZoneId: '/subscriptions/<connectivity-sub>/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net'
  }
}
```

## Required tags

Deploy with enforcement off first, check compliance for a couple of weeks, then switch it on:

```bash
az deployment mg create \
  --management-group-id landingzones \
  --location westeurope \
  --template-file governance/required-tags/main.bicep \
  --parameters enforcementMode=DoNotEnforce
```

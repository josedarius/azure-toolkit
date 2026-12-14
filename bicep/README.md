# Bicep

| Template | Scope | Purpose |
| --- | --- | --- |
| [`modules/private-dns-zones`](modules/private-dns-zones/main.bicep) | resource group | Central `privatelink.*` zones, each linked to the hub virtual network |
| [`modules/private-endpoint`](modules/private-endpoint/main.bicep) | resource group | Private Endpoint plus DNS zone group, so the A record is managed for you |
| [`governance/management-groups`](governance/management-groups/main.bicep) | tenant | Landing zone management group hierarchy, subscription placement, default group for new subscriptions |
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

## Management group hierarchy

Preview first. `what-if` shows every group it will create and every subscription it will move:

```bash
az deployment tenant what-if \
  --location westeurope \
  --template-file governance/management-groups/main.bicep \
  --parameters prefix=myorg \
  --parameters subscriptionPlacement='{"connectivity":["<subscription-id>"],"corp":["<subscription-id>"]}'
```

Then run the same command with `create` instead of `what-if`. Management group IDs cannot be
changed later, so settle the prefix before the first deployment.

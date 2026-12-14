// Central privatelink.* DNS zones, created once and linked to the hub virtual network.
// Deploy into the connectivity subscription. Spokes resolve through the hub's DNS
// Private Resolver, so they do not need their own links.
//
// Blog post: https://cloudwithdarius.de/blog/private-endpoints-dns-at-scale/
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Central Private DNS zones'
metadata author = 'Darius James'
metadata description = 'Creates privatelink.* zones and links them to the hub virtual network.'

@description('Resource ID of the hub virtual network.')
param hubVnetId string

@description('Zones to create. Defaults cover the services most estates need first.')
param zoneNames array = [
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.dfs.${environment().suffixes.storage}'
  'privatelink.file.${environment().suffixes.storage}'
  'privatelink.vaultcore.azure.net'
  'privatelink${environment().suffixes.sqlServerHostname}'
  'privatelink.azurewebsites.net'
  'privatelink.azurecr.io'
]

@description('Tags applied to every zone.')
param tags object = {}

resource zones 'Microsoft.Network/privateDnsZones@2020-06-01' = [for zone in zoneNames: {
  name: zone
  location: 'global'
  tags: tags
}]

resource hubLinks 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = [for (zone, i) in zoneNames: {
  parent: zones[i]
  name: 'link-hub'
  location: 'global'
  tags: tags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: hubVnetId
    }
  }
}]

@description('Map of zone name to resource ID, for use in Private Endpoint zone groups.')
output zoneIds object = toObject(zoneNames, name => name, name => resourceId('Microsoft.Network/privateDnsZones', name))

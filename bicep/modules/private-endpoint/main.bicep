// A Private Endpoint with a DNS zone group, so Azure creates and removes the
// A record in the central privatelink.* zone automatically.
//
// Blog post: https://cloudwithdarius.de/blog/private-endpoints-dns-at-scale/
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Private Endpoint with DNS zone group'
metadata author = 'Darius James'
metadata description = 'Creates a Private Endpoint for one sub-resource and registers it in a central Private DNS zone.'

@description('Name of the Private Endpoint, for example pe-stdemo01-blob.')
param name string

@description('Location of the Private Endpoint. Must match the subnet\'s region.')
param location string = resourceGroup().location

@description('Resource ID of the subnet the endpoint gets its IP from.')
param subnetId string

@description('Resource ID of the target service, for example a storage account.')
param privateLinkServiceId string

@description('Sub-resource (group ID), for example blob, dfs, vault or sqlServer.')
param groupId string

@description('Resource ID of the matching privatelink.* Private DNS zone.')
param privateDnsZoneId string

@description('Optional fixed name for the endpoint\'s network interface.')
param customNetworkInterfaceName string = ''

param tags object = {}

resource pe 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    subnet: {
      id: subnetId
    }
    customNetworkInterfaceName: empty(customNetworkInterfaceName) ? null : customNetworkInterfaceName
    privateLinkServiceConnections: [
      {
        name: groupId
        properties: {
          privateLinkServiceId: privateLinkServiceId
          groupIds: [
            groupId
          ]
        }
      }
    ]
  }
}

resource zoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: pe
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: replace(last(split(privateDnsZoneId, '/')), '.', '-')
        properties: {
          privateDnsZoneId: privateDnsZoneId
        }
      }
    ]
  }
}

output id string = pe.id
output name string = pe.name

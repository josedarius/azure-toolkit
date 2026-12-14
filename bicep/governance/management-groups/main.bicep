// Management group hierarchy for an Azure landing zone.
//
//   Tenant Root Group
//   └── <prefix>                       intermediate root, where tenant-wide policy goes
//       ├── <prefix>-platform
//       │   ├── <prefix>-management
//       │   ├── <prefix>-connectivity
//       │   └── <prefix>-identity
//       ├── <prefix>-landingzones
//       │   ├── <prefix>-corp           workloads connected to the corporate network
//       │   └── <prefix>-online         internet-facing workloads
//       ├── <prefix>-sandbox
//       └── <prefix>-decommissioned
//
// Optionally moves existing subscriptions into place and makes the sandbox the default
// management group for new subscriptions.
//
// Deploy at tenant scope. You need Management Group Contributor (or Owner) at the
// Tenant Root Group:
//   az deployment tenant create --location westeurope \
//     --template-file main.bicep --parameters prefix=contoso
//
// Blog post: https://cloudwithdarius.de/blog/landing-zones-management-group-hierarchy/
//
// Author: Darius James · https://cloudwithdarius.de

targetScope = 'tenant'

metadata name = 'Landing zone management group hierarchy'
metadata author = 'Darius James'
metadata description = 'Creates the management group hierarchy for a landing zone and optionally places subscriptions.'

@description('Short prefix for every management group ID. IDs cannot be renamed later, so choose carefully.')
@minLength(2)
@maxLength(10)
param prefix string

@description('Display name of the intermediate root management group.')
param rootDisplayName string = prefix

@description('Parent of the intermediate root. Leave empty for the Tenant Root Group.')
param parentManagementGroupId string = ''

@description('Subscriptions to move, keyed by the short name of the target group, for example { "connectivity": ["<subscription-id>"] }.')
param subscriptionPlacement object = {}

@description('Make the sandbox group the default for new subscriptions. Changes a tenant-wide setting.')
param setSandboxAsDefault bool = false

@description('Require write access on the Tenant Root Group to create new management groups. Changes a tenant-wide setting.')
param requireAuthorizationForGroupCreation bool = false

var rootId = prefix
var parentId = empty(parentManagementGroupId) ? tenant().tenantId : parentManagementGroupId

// Level 1 below the intermediate root
var level1 = [
  { key: 'platform', displayName: 'Platform' }
  { key: 'landingzones', displayName: 'Landing zones' }
  { key: 'sandbox', displayName: 'Sandbox' }
  { key: 'decommissioned', displayName: 'Decommissioned' }
]

// Level 2, each under a level 1 group
var level2 = [
  { key: 'management', displayName: 'Management', parent: 'platform' }
  { key: 'connectivity', displayName: 'Connectivity', parent: 'platform' }
  { key: 'identity', displayName: 'Identity', parent: 'platform' }
  { key: 'corp', displayName: 'Corp', parent: 'landingzones' }
  { key: 'online', displayName: 'Online', parent: 'landingzones' }
]

var allKeys = concat(map(level1, g => g.key), map(level2, g => g.key))

// Flatten { group: [subscriptions] } into one list of pairs. An unknown group name fails the
// deployment, because the target management group does not exist.
var placements = flatten(map(items(subscriptionPlacement), p => map(p.value, s => {
  group: p.key
  subscriptionId: s
})))

resource root 'Microsoft.Management/managementGroups@2023-04-01' = {
  name: rootId
  properties: {
    displayName: rootDisplayName
    details: {
      parent: {
        id: tenantResourceId('Microsoft.Management/managementGroups', parentId)
      }
    }
  }
}

resource firstLevel 'Microsoft.Management/managementGroups@2023-04-01' = [for g in level1: {
  name: '${prefix}-${g.key}'
  properties: {
    displayName: g.displayName
    details: {
      parent: {
        id: root.id
      }
    }
  }
}]

resource secondLevel 'Microsoft.Management/managementGroups@2023-04-01' = [for g in level2: {
  name: '${prefix}-${g.key}'
  properties: {
    displayName: g.displayName
    details: {
      parent: {
        id: tenantResourceId('Microsoft.Management/managementGroups', '${prefix}-${g.parent}')
      }
    }
  }
  dependsOn: [
    firstLevel
  ]
}]

resource subscriptionMoves 'Microsoft.Management/managementGroups/subscriptions@2023-04-01' = [for p in placements: {
  name: '${prefix}-${p.group}/${p.subscriptionId}'
  dependsOn: [
    firstLevel
    secondLevel
  ]
}]

resource tenantRoot 'Microsoft.Management/managementGroups@2023-04-01' existing = {
  name: tenant().tenantId
}

resource hierarchySettings 'Microsoft.Management/managementGroups/settings@2023-04-01' = if (setSandboxAsDefault || requireAuthorizationForGroupCreation) {
  parent: tenantRoot
  name: 'default'
  properties: {
    defaultManagementGroup: setSandboxAsDefault ? tenantResourceId('Microsoft.Management/managementGroups', '${prefix}-sandbox') : null
    requireAuthorizationForGroupCreation: requireAuthorizationForGroupCreation
  }
  dependsOn: [
    firstLevel
  ]
}

@description('Resource ID of the intermediate root management group.')
output rootManagementGroupId string = root.id

@description('Management group IDs by short name, ready to use as deployment targets.')
output managementGroups object = toObject(allKeys, k => k, k => '${prefix}-${k}')

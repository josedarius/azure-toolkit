// Required tags, enforced the way that survives real teams:
//   - Deny resource groups without the tag
//   - Inherit the tag from the resource group onto resources (Modify)
//
// Deploy at management group scope:
//   az deployment mg create --management-group-id landingzones \
//     --location westeurope --template-file main.bicep
//
// Blog post: https://cloudwithdarius.de/blog/tagging-that-survives-real-teams/
//
// Author: Darius James · https://cloudwithdarius.de

targetScope = 'managementGroup'

metadata name = 'Required tags with inheritance'
metadata author = 'Darius James'
metadata description = 'Requires tags on resource groups and inherits them onto resources.'

@description('Region for the managed identities used by the Modify assignments.')
param location string = deployment().location

@description('Tags every resource group must carry.')
param requiredTags array = [
  'Owner'
  'CostCenter'
  'Environment'
]

@description('Start with DoNotEnforce, review compliance, then switch to Default.')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'DoNotEnforce'

// Built-in definitions
var requireTagOnRg = '/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025'
var inheritTagFromRg = '/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070'
// Tag Contributor: enough to write tags, nothing else
var tagContributorRoleId = '4a9ae827-6dc8-4573-8ac7-8239d42aa03f'

resource requireOnRg 'Microsoft.Authorization/policyAssignments@2024-04-01' = [for tag in requiredTags: {
  name: take('req-rg-${toLower(tag)}', 24)
  properties: {
    displayName: 'Require ${tag} tag on resource groups'
    policyDefinitionId: requireTagOnRg
    enforcementMode: enforcementMode
    parameters: {
      tagName: {
        value: tag
      }
    }
    nonComplianceMessages: [
      {
        message: 'Resource groups must have a ${tag} tag. Add it to the resource group and deploy again.'
      }
    ]
  }
}]

resource inherit 'Microsoft.Authorization/policyAssignments@2024-04-01' = [for tag in requiredTags: {
  name: take('inh-${toLower(tag)}', 24)
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'Inherit ${tag} tag from the resource group'
    policyDefinitionId: inheritTagFromRg
    parameters: {
      tagName: {
        value: tag
      }
    }
  }
}]

resource tagContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for (tag, i) in requiredTags: {
  name: guid(managementGroup().id, inherit[i].id, tagContributorRoleId)
  properties: {
    roleDefinitionId: tenantResourceId('Microsoft.Authorization/roleDefinitions', tagContributorRoleId)
    principalId: inherit[i].identity.principalId
    principalType: 'ServicePrincipal'
  }
}]

output inheritAssignmentIds array = [for (tag, i) in requiredTags: inherit[i].id]

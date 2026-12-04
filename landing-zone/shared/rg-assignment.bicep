// Přiřazení iniciativy na resource group (sdílené předplatné) a role pro managed identity.
targetScope = 'resourceGroup'

param suffix string
param location string
param policySetId string
param allowedLocations array

var roleIds = [
  '4a9ae827-6dc8-4573-8ac7-8239d42aa03f' // Tag Contributor
  'b24988ac-6180-42a0-ab88-20f7382dd24c' // Contributor
]

resource assignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'acme-baseline-${suffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'AcmeSoft baseline (${suffix}, resource group)'
    policyDefinitionId: policySetId
    parameters: {
      allowedLocations: { value: allowedLocations }
    }
  }
}

resource miRoles 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for roleId in roleIds: {
  name: guid(resourceGroup().id, assignment.id, roleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleId)
    principalId: assignment.identity.principalId
    principalType: 'ServicePrincipal'
  }
}]

output assignmentId string = assignment.id

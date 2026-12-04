// Přiřazení vestavěné politiky "Inherit a tag from the resource group if missing" na resource group
// s managed identity a rolí pro efekt Modify. Nasazení:
//   az deployment group create -g rg-finops-s01 -f assign-inherit-tag.bicep -p suffix=s01
targetScope = 'resourceGroup'

@description('Vaše přípona účastníka, například s01.')
param suffix string

@description('Tag, který se dědí z resource group.')
param tagName string = 'Application'

param location string = resourceGroup().location

// vestavěná definice: Inherit a tag from the resource group if missing
var builtinInheritTag = tenantResourceId('Microsoft.Authorization/policyDefinitions', 'ea3f2387-9b95-492a-a190-fcdc54f7b070')
// Contributor (vestavěná politika ho uvádí v roleDefinitionIds)
var contributorRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b24988ac-6180-42a0-ab88-20f7382dd24c')

resource assignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'inherit-app-${suffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'Dědění tagu ${tagName} z resource group (${suffix})'
    policyDefinitionId: builtinInheritTag
    parameters: {
      tagName: {
        value: tagName
      }
    }
  }
}

resource roleForIdentity 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, assignment.id, contributorRole)
  properties: {
    roleDefinitionId: contributorRole
    principalId: assignment.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output assignmentId string = assignment.id

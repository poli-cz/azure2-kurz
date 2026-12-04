// Hierarchie management groups AcmeSoft pod vaší skupinou AZ2-sXX.
// Nasazuje se na úrovni management group, samotné skupiny vznikají v oboru tenantu (scope: tenant()).
targetScope = 'managementGroup'

@description('Předpona názvů, například az2-s01')
param prefix string

@description('ID nadřazené management group (vaše AZ2-sXX)')
param parentMgId string

var parentId = tenantResourceId('Microsoft.Management/managementGroups', parentMgId)

resource platform 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-platform'
  properties: {
    displayName: '${prefix}-platform'
    details: { parent: { id: parentId } }
  }
}

resource landingzones 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-landingzones'
  properties: {
    displayName: '${prefix}-landingzones'
    details: { parent: { id: parentId } }
  }
}

resource corp 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-corp'
  properties: {
    displayName: '${prefix}-corp'
    details: { parent: { id: landingzones.id } }
  }
}

resource online 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-online'
  properties: {
    displayName: '${prefix}-online'
    details: { parent: { id: landingzones.id } }
  }
}

resource sandbox 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-sandbox'
  properties: {
    displayName: '${prefix}-sandbox'
    details: { parent: { id: parentId } }
  }
}

resource decommissioned 'Microsoft.Management/managementGroups@2023-04-01' = {
  scope: tenant()
  name: '${prefix}-decommissioned'
  properties: {
    displayName: '${prefix}-decommissioned'
    details: { parent: { id: parentId } }
  }
}

output managementGroups array = [
  platform.name
  landingzones.name
  corp.name
  online.name
  sandbox.name
  decommissioned.name
]

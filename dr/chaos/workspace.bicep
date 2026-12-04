// Volitelná varianta Mini-labu 9: Chaos Studio Workspace nad resource group, kterou založil main.bicep.
// Workspace jde vytvořit jen v několika regionech, z regionů kurzu jen v North Europe. Cíl může zůstat ve West Europe.
// Nejdřív ověřte, že předplatné typ workspaces nabízí:
//   az provider show -n Microsoft.Chaos --query "resourceTypes[].resourceType" -o tsv
//   az deployment group create -g rg-chaos-s01 -f workspace.bicep -p suffix=s01
// Nasazení běh nespustí. Scénář DNS Outage spustíte v portálu (Chaos Studio > Workspaces > Scenarios).

@description('Přípona účastníka, například s01.')
param suffix string = 's01'

@description('Region workspace.')
param location string = 'northeurope'

@description('Nasadit i ukázkový vlastní scénář s restartem VM (bez VM ve scope skončí akce stavem Skipped).')
param deployRestartScenario bool = false

var readerRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'acdd72a7-3385-48ef-bd42-f606fba81ae7')
var networkContributorRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4d97b98b-1d4f-4787-a291-c67834d212e7')

resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' existing = {
  name: 'nsg-app-${suffix}'
}

resource ws 'Microsoft.Chaos/workspaces@2026-08-01-preview' = {
  name: 'chaos-dr-${suffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    scopes: [
      resourceGroup().id
    ]
  }
}

// Reader na scope: bez něj workspace nic neobjeví a knihovna scénářů zůstane prázdná.
resource readerOnScope 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, ws.id, 'reader')
  properties: {
    principalId: ws.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: readerRoleId
  }
}

// Network Contributor jen na testovanou NSG: akce Apply NSG rule nesmí zasáhnout nic jiného.
resource netContribOnNsg 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(nsg.id, ws.id, 'network-contributor')
  scope: nsg
  properties: {
    principalId: ws.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: networkContributorRoleId
  }
}

// microsoft-compute-restart/1.0 je akce typu Discrete (jeden restart, nic nevrací).
resource restartScenario 'Microsoft.Chaos/workspaces/scenarios@2026-08-01-preview' = if (deployRestartScenario) {
  parent: ws
  name: 'vm-restart'
  properties: {
    description: 'Restart všech VM ve scope workspace (ukázka vlastního scénáře).'
    parameters: []
    actions: [
      {
        name: 'restart'
        actionId: 'microsoft-compute-restart/1.0'
        description: 'Restart VM přes Azure Resource Manager.'
        duration: 'PT5M'
      }
    ]
  }
}

output workspaceName string = ws.name

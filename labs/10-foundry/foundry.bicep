// Lab 10: Foundry resource, projekt a nasazený model. Spuštění je v labs/10-foundry.md.
param nazev string
param region string = resourceGroup().location
param model string = 'gpt-6-luna'
param verze string = '2026-09-22'
@description('Tisíce tokenů za minutu')
param kapacita int = 10

resource foundry 'Microsoft.CognitiveServices/accounts@2025-06-01' = {
  name: nazev
  location: region
  kind: 'AIServices'
  sku: { name: 'S0' }
  identity: { type: 'SystemAssigned' }
  properties: {
    customSubDomainName: nazev
    allowProjectManagement: true
    disableLocalAuth: true
  }
}

resource projekt 'Microsoft.CognitiveServices/accounts/projects@2025-06-01' = {
  parent: foundry
  name: 'proj-asistent'
  location: region
  identity: { type: 'SystemAssigned' }
  properties: {}
}

resource nasazeni 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = {
  parent: foundry
  name: '${model}-dz'
  sku: { name: 'DataZoneStandard', capacity: kapacita }
  properties: {
    model: { format: 'OpenAI', name: model, version: verze }
    raiPolicyName: 'Microsoft.DefaultV2'
    versionUpgradeOption: 'OnceCurrentVersionExpired'
  }
  dependsOn: [ projekt ]
}

output endpoint string = projekt.properties.endpoints['AI Foundry API']

// Záložní varianta Workshopu 1 pro sdílené předplatné (víc účastníků v jednom AZURE-TRAIN-01).
// Předplatné se nepřesouvá. Definice se uloží na předplatné s vaší příponou a iniciativa (regiony, tagy, audit
// diagnostiky) i zákaz veřejné IP
// se přiřadí jen na vaši resource group.
//   az deployment sub create --location westeurope --name ws1-shared-s01 \
//     --template-file shared/rg-variant.bicep --parameters suffix=s01
targetScope = 'subscription'

@description('Vaše přípona, například s01')
param suffix string

param location string = 'westeurope'

param allowedLocations array = [
  'westeurope'
  'northeurope'
]

var rgName = 'rg-ws1-test-weu-${suffix}'
var rgTagDef = loadJsonContent('../policies/acme-rg-costcenter-modify.json')
var pipDef = loadJsonContent('../policies/acme-deny-public-ip.json')

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: location
  tags: {
    CostCenter: 'CC-PLATFORM'
    Owner: 'platform@acmesoft.example'
    Environment: 'test'
    Application: 'internal'
    DataClass: 'internal'
  }
}

resource rgCostCenter 'Microsoft.Authorization/policyDefinitions@2023-04-01' = {
  name: '${rgTagDef.name}-${suffix}'
  properties: rgTagDef.properties
}

resource denyPublicIp 'Microsoft.Authorization/policyDefinitions@2023-04-01' = {
  name: '${pipDef.name}-${suffix}'
  properties: pipDef.properties
}

resource baseline 'Microsoft.Authorization/policySetDefinitions@2023-04-01' = {
  name: 'acme-baseline-${suffix}'
  properties: {
    displayName: 'AcmeSoft baseline (${suffix}, sdílené předplatné)'
    policyType: 'Custom'
    metadata: {
      category: 'AcmeSoft'
      version: '1.0.0'
    }
    parameters: {
      allowedLocations: {
        type: 'Array'
        metadata: { displayName: 'Povolené regiony', strongType: 'location' }
      }
    }
    policyDefinitions: [
      {
        policyDefinitionReferenceId: 'allowedLocations'
        policyDefinitionId: '/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c'
        parameters: {
          listOfAllowedLocations: { value: '[parameters(\'allowedLocations\')]' }
        }
      }
      {
        policyDefinitionReferenceId: 'inheritCostCenter'
        policyDefinitionId: '/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070'
        parameters: {
          tagName: { value: 'CostCenter' }
        }
      }
      {
        policyDefinitionReferenceId: 'rgCostCenter'
        policyDefinitionId: rgCostCenter.id
        parameters: {
          tagName: { value: 'CostCenter' }
        }
      }
      {
        policyDefinitionReferenceId: 'auditDiagnostics'
        policyDefinitionId: '/providers/Microsoft.Authorization/policyDefinitions/7f89b1eb-583c-429a-8828-af049802c1d9'
        parameters: {
          listOfResourceTypes: {
            value: [
              'Microsoft.KeyVault/vaults'
              'Microsoft.Network/networkSecurityGroups'
            ]
          }
          logsEnabled: { value: true }
          metricsEnabled: { value: false }
        }
      }
      {
        policyDefinitionReferenceId: 'denyPublicIp'
        policyDefinitionId: denyPublicIp.id
        parameters: {
          effect: { value: 'Deny' }
        }
      }
    ]
  }
}

module assignment 'rg-assignment.bicep' = {
  name: 'ws1-shared-assign-${suffix}'
  scope: rg
  params: {
    suffix: suffix
    location: location
    policySetId: baseline.id
    allowedLocations: allowedLocations
  }
}

output assignmentId string = assignment.outputs.assignmentId

// Krok 2 Workshopu 1: vlastní definice, iniciativa AcmeSoft baseline a přiřazení.
// Definice a iniciativa se ukládají na vaši AZ2-sXX, baseline se přiřazuje tamtéž (platí pro celou vaši hierarchii),
// zákaz veřejných IP jen na az2-sXX-corp. Předpokladem je hotový krok 1 (01-hierarchy.bicep).
//   az deployment mg create --management-group-id AZ2-s01 --location westeurope \
//     --name ws1-policies --template-file 02-policies.bicep --parameters main.bicepparam
targetScope = 'managementGroup'

@description('Vaše přípona, například s01')
param suffix string

@description('Region managed identity přiřazení (Modify ji potřebuje)')
param location string = 'westeurope'

@description('Povolené regiony AcmeSoft')
param allowedLocations array = [
  'westeurope'
  'northeurope'
]

@description('Hodnota CostCenter pro resource groups bez tagu')
param costCenterDefault string = 'CC-UNASSIGNED'

@description('Typy zdrojů, u kterých se audituje diagnostické nastavení')
param diagnosticResourceTypes array = [
  'Microsoft.KeyVault/vaults'
  'Microsoft.Network/networkSecurityGroups'
]

@description('Default = vynucovat, DoNotEnforce = jen vyhodnocovat (bezpečné zavedení)')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'Default'

@description('Pořadí pokusu. Zvyšte, když opakované nasazení hlásí RoleAssignmentUpdateNotPermitted (po smazaném přiřazení zůstaly role staré identity)')
param pokus string = '1'

var prefix = 'az2-${suffix}'
var rgTagDef = loadJsonContent('policies/acme-rg-costcenter-modify.json')
var pipDef = loadJsonContent('policies/acme-deny-public-ip.json')

// vestavěné definice (ID ověřena v repozitáři Azure/azure-policy, 11/2026)
var builtin = {
  allowedLocations: '/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c'
  allowedLocationsRg: '/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988'
  inheritTagIfMissing: '/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070'
  auditDiagnostics: '/providers/Microsoft.Authorization/policyDefinitions/7f89b1eb-583c-429a-8828-af049802c1d9'
}

// role pro managed identity přiřazení: Tag Contributor (vlastní Modify) a Contributor (vestavěné dědění tagu)
var roleIds = [
  '4a9ae827-6dc8-4573-8ac7-8239d42aa03f'
  'b24988ac-6180-42a0-ab88-20f7382dd24c'
]

resource rgCostCenter 'Microsoft.Authorization/policyDefinitions@2023-04-01' = {
  name: rgTagDef.name
  properties: rgTagDef.properties
}

resource denyPublicIp 'Microsoft.Authorization/policyDefinitions@2023-04-01' = {
  name: pipDef.name
  properties: pipDef.properties
}

resource baseline 'Microsoft.Authorization/policySetDefinitions@2023-04-01' = {
  name: 'acme-baseline'
  properties: {
    displayName: 'AcmeSoft baseline'
    description: 'Firemní pravidla AcmeSoft: regiony v EU, tag CostCenter, dědění tagu a audit diagnostiky.'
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
      costCenterDefault: {
        type: 'String'
        defaultValue: 'CC-UNASSIGNED'
        metadata: { displayName: 'Výchozí CostCenter' }
      }
      diagnosticResourceTypes: {
        type: 'Array'
        metadata: { displayName: 'Typy zdrojů s auditem diagnostiky', strongType: 'resourceTypes' }
      }
    }
    policyDefinitions: [
      {
        policyDefinitionReferenceId: 'allowedLocations'
        policyDefinitionId: builtin.allowedLocations
        parameters: {
          listOfAllowedLocations: { value: '[parameters(\'allowedLocations\')]' }
        }
      }
      {
        policyDefinitionReferenceId: 'allowedLocationsRg'
        policyDefinitionId: builtin.allowedLocationsRg
        parameters: {
          listOfAllowedLocations: { value: '[parameters(\'allowedLocations\')]' }
        }
      }
      {
        policyDefinitionReferenceId: 'rgCostCenter'
        policyDefinitionId: rgCostCenter.id
        parameters: {
          tagName: { value: 'CostCenter' }
          tagValue: { value: '[parameters(\'costCenterDefault\')]' }
        }
      }
      {
        policyDefinitionReferenceId: 'inheritCostCenter'
        policyDefinitionId: builtin.inheritTagIfMissing
        parameters: {
          tagName: { value: 'CostCenter' }
        }
      }
      {
        policyDefinitionReferenceId: 'auditDiagnostics'
        policyDefinitionId: builtin.auditDiagnostics
        parameters: {
          listOfResourceTypes: { value: '[parameters(\'diagnosticResourceTypes\')]' }
          logsEnabled: { value: true }
          metricsEnabled: { value: false }
        }
      }
    ]
  }
}

resource baselineAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'acme-baseline'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'AcmeSoft baseline (${prefix})'
    policyDefinitionId: baseline.id
    enforcementMode: enforcementMode
    parameters: {
      allowedLocations: { value: allowedLocations }
      costCenterDefault: { value: costCenterDefault }
      diagnosticResourceTypes: { value: diagnosticResourceTypes }
    }
    nonComplianceMessages: [
      {
        message: 'Porušení firemních pravidel AcmeSoft. Podrobnosti najdete v Azure Policy > Compliance.'
      }
      {
        message: 'AcmeSoft povoluje jen regiony West Europe a North Europe.'
        policyDefinitionReferenceId: 'allowedLocations'
      }
    ]
  }
}

// managed identity přiřazení dostane role, které uvádějí definice Modify (roleDefinitionIds)
resource miRoles 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for roleId in roleIds: {
  name: guid(managementGroup().id, baselineAssignment.id, roleId, pokus)
  properties: {
    roleDefinitionId: tenantResourceId('Microsoft.Authorization/roleDefinitions', roleId)
    principalId: baselineAssignment.identity.principalId
    principalType: 'ServicePrincipal'
  }
}]

module corp 'modules/corp-assignment.bicep' = {
  name: 'ws1-corp-${suffix}'
  scope: managementGroup('${prefix}-corp')
  params: {
    denyPublicIpDefinitionId: denyPublicIp.id
    enforcementMode: enforcementMode
  }
}

output baselineAssignmentId string = baselineAssignment.id
output corpAssignmentId string = corp.outputs.assignmentId
output assignmentPrincipalId string = baselineAssignment.identity.principalId

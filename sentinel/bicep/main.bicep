// Workshop 2 (AZURE2): Log Analytics workspace s Microsoft Sentinelem, analytické pravidlo, playbook a automation rule.
// Nasazení do vaší resource group (Cloud Shell, Bash):
//   az group create -n rg-sentinel-s01 -l westeurope
//   az deployment group create -g rg-sentinel-s01 -f main.bicep -p main.bicepparam
// Konektor Azure Activity (diagnostic setting předplatného) je zvlášť v activity-log.bicep (rozsah předplatného).

@description('Přípona účastníka, například s01')
param suffix string

@description('Region workspace a playbooku')
param location string = resourceGroup().location

@description('Object ID service principalu „Azure Security Insights“ ve vašem tenantu (az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv). Prázdné = oprávnění playbooku nastavíte v portálu.')
param sentinelPrincipalId string = ''

@description('Povinné tagy AcmeSoft')
param tags object = {
  CostCenter: 'CC-PLATFORM'
  Owner: 'platform@acmesoft.example'
  Environment: 'sandbox'
  Application: 'internal'
  DataClass: 'internal'
}

var workspaceName = 'law-sentinel-${suffix}'
var playbookName = 'logic-az2-incident-comment-${suffix}'

// Vestavěné role (GUID z dokumentace Azure built-in roles)
var roleSentinelResponder = '3e150937-b8fe-4cfb-8069-0eaf05ecd056'
var roleSentinelAutomationContributor = 'f4c81013-99ee-4d62-a7ee-b3f1f648599a'

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 90
  }
}

// Zapnutí Microsoft Sentinelu na workspace
resource sentinel 'Microsoft.SecurityInsights/onboardingStates@2025-09-01' = {
  scope: workspace
  name: 'default'
  properties: {}
}

module rule 'rule-nsg.bicep' = {
  name: 'az2-rule-nsg'
  params: {
    workspaceName: workspace.name
  }
  dependsOn: [
    sentinel
  ]
}

module playbook 'playbook.bicep' = {
  name: 'az2-playbook'
  params: {
    playbookName: playbookName
    location: location
    tags: tags
  }
}

// Identita playbooku smí přidávat komentáře k incidentům (Microsoft Sentinel Responder na resource group)
resource playbookResponder 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, playbookName, roleSentinelResponder)
  properties: {
    principalId: playbook.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleSentinelResponder)
  }
}

// Sentinel smí spouštět playbooky v této resource group (Playbook permissions v portálu)
resource sentinelAutomation 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(sentinelPrincipalId)) {
  name: guid(resourceGroup().id, 'azure-security-insights', roleSentinelAutomationContributor)
  properties: {
    principalId: sentinelPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleSentinelAutomationContributor)
  }
}

// Automation rule: incident z pravidla AZ2 dostane tag a spustí playbook
resource automation 'Microsoft.SecurityInsights/automationRules@2025-09-01' = {
  scope: workspace
  name: guid(workspace.id, 'az2-automation-nsg')
  properties: {
    displayName: 'AZ2 – tag a komentář k incidentu NSG'
    order: 1
    triggeringLogic: {
      isEnabled: true
      triggersOn: 'Incidents'
      triggersWhen: 'Created'
      conditions: [
        {
          conditionType: 'Property'
          conditionProperties: {
            propertyName: 'IncidentRelatedAnalyticRuleIds'
            operator: 'Contains'
            propertyValues: [
              rule.outputs.ruleResourceId
            ]
          }
        }
      ]
    }
    actions: [
      {
        order: 1
        actionType: 'ModifyProperties'
        actionConfiguration: {
          labels: [
            {
              labelName: 'az2-nsg-mgmt-port'
            }
          ]
        }
      }
      {
        order: 2
        actionType: 'RunPlaybook'
        actionConfiguration: {
          logicAppResourceId: playbook.outputs.playbookId
          tenantId: tenant().tenantId
        }
      }
    ]
  }
  dependsOn: [
    playbookResponder
    sentinelAutomation
  ]
}

output workspaceId string = workspace.id
output playbookPrincipalId string = playbook.outputs.principalId

// Analytické pravidlo Microsoft Sentinelu (Scheduled): NSG pravidlo otevírá port správy z internetu.
// Dotaz se načítá ze souboru ../kql/nsg-open-mgmt-port.kql, aby deck, repo i pravidlo měly stejný text.

@description('Název Log Analytics workspace se zapnutým Microsoft Sentinelem')
param workspaceName string

@description('Pevné ID pravidla (GUID), stejné při opakovaném nasazení')
param ruleId string = guid(resourceGroup().id, workspaceName, 'az2-nsg-open-mgmt-port')

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: workspaceName
}

resource rule 'Microsoft.SecurityInsights/alertRules@2025-09-01' = {
  scope: workspace
  name: ruleId
  kind: 'Scheduled'
  properties: {
    displayName: 'AZ2 – NSG otevírá port správy z internetu'
    description: 'Nové nebo změněné příchozí pravidlo NSG povoluje port 22 nebo 3389 ze zdroje Internet, * nebo 0.0.0.0/0.'
    severity: 'Medium'
    enabled: true
    query: loadTextContent('../kql/nsg-open-mgmt-port.kql')
    queryFrequency: 'PT5M'
    queryPeriod: 'PT30M'
    triggerOperator: 'GreaterThan'
    triggerThreshold: 0
    suppressionDuration: 'PT1H'
    suppressionEnabled: false
    tactics: [
      'InitialAccess'
      'DefenseEvasion'
    ]
    techniques: [
      'T1133'
      'T1562'
    ]
    entityMappings: [
      {
        entityType: 'Account'
        fieldMappings: [
          {
            identifier: 'FullName'
            columnName: 'Caller'
          }
        ]
      }
      {
        entityType: 'IP'
        fieldMappings: [
          {
            identifier: 'Address'
            columnName: 'CallerIpAddress'
          }
        ]
      }
      {
        entityType: 'AzureResource'
        fieldMappings: [
          {
            identifier: 'ResourceId'
            columnName: 'NsgRule'
          }
        ]
      }
    ]
    eventGroupingSettings: {
      aggregationKind: 'SingleAlert'
    }
    incidentConfiguration: {
      createIncident: true
      groupingConfiguration: {
        enabled: true
        reopenClosedIncident: false
        lookbackDuration: 'PT1H'
        matchingMethod: 'AllEntities'
        groupByEntities: []
        groupByAlertDetails: []
        groupByCustomDetails: []
      }
    }
  }
}

output ruleResourceId string = rule.id

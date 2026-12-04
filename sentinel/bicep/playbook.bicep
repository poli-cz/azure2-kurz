// Playbook Microsoft Sentinelu: Logic App (Consumption) se spouštěčem „Microsoft Sentinel incident“,
// která k incidentu přidá komentář. Přihlašuje se managed identity, žádné heslo ani tajemství.
// Roli Microsoft Sentinel Responder pro identitu playbooku přidělí main.bicep.

@description('Název Logic App, například logic-az2-incident-comment-s01')
param playbookName string

@description('Region (pro kurz West Europe)')
param location string = resourceGroup().location

@description('Tagy podle konvence AcmeSoft')
param tags object = {}

var connectionName = 'azuresentinel-${playbookName}'
var managedApiId = subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'azuresentinel')

resource connection 'Microsoft.Web/connections@2016-06-01' = {
  name: connectionName
  location: location
  tags: tags
  #disable-next-line BCP187
  kind: 'V1'
  properties: {
    displayName: connectionName
    customParameterValues: {}
    #disable-next-line BCP037
    parameterValueType: 'Alternative'
    api: {
      id: managedApiId
    }
  }
}

resource playbook 'Microsoft.Logic/workflows@2019-05-01' = {
  name: playbookName
  location: location
  tags: union(tags, {
    'hidden-SentinelTemplateName': 'AZ2-incident-comment'
  })
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    state: 'Enabled'
    definition: {
      '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
      contentVersion: '1.0.0.0'
      parameters: {
        '$connections': {
          defaultValue: {}
          type: 'Object'
        }
      }
      triggers: {
        Microsoft_Sentinel_incident: {
          type: 'ApiConnectionWebhook'
          inputs: {
            body: {
              callback_url: '@{listCallbackUrl()}'
            }
            host: {
              connection: {
                name: '@parameters(\'$connections\')[\'azuresentinel\'][\'connectionId\']'
              }
            }
            path: '/incident-creation'
          }
        }
      }
      actions: {
        'Add_comment_to_incident_(V3)': {
          runAfter: {}
          type: 'ApiConnection'
          inputs: {
            body: {
              incidentArmId: '@triggerBody()?[\'object\']?[\'id\']'
              message: '<p>Playbook AZ2: incident @{triggerBody()?[\'object\']?[\'properties\']?[\'incidentNumber\']} (@{triggerBody()?[\'object\']?[\'properties\']?[\'severity\']}) převzat automaticky. Postup: ověřte autora změny (Caller), pravidlo NSG odstraňte nebo omezte na IP správy a výsledek zapište do komentáře.</p>'
            }
            host: {
              connection: {
                name: '@parameters(\'$connections\')[\'azuresentinel\'][\'connectionId\']'
              }
            }
            method: 'post'
            path: '/Incidents/Comment'
          }
        }
      }
      outputs: {}
    }
    parameters: {
      '$connections': {
        value: {
          azuresentinel: {
            connectionId: connection.id
            connectionName: connectionName
            id: managedApiId
            connectionProperties: {
              authentication: {
                type: 'ManagedServiceIdentity'
              }
            }
          }
        }
      }
    }
  }
}

output playbookId string = playbook.id
output principalId string = playbook.identity.principalId

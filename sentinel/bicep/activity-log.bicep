// Konektor Azure Activity bez Azure Policy: diagnostic setting předplatného posílá Activity log do workspace.
// Nasazení (rozsah předplatného):
//   az deployment sub create -l westeurope -f activity-log.bicep -p workspaceId=<ID workspace z výstupu main.bicep>
// Pozor: předplatné má nejvýš 5 diagnostic settings. Ve sdíleném předplatném dejte každému vlastní název:
//   -p settingName=az2-activity-s01
// Diagnostic setting leží na předplatném, smazání resource group ho neodstraní (viz labs/05-workshop2-sentinel/uklid.sh).
targetScope = 'subscription'

@description('Resource ID Log Analytics workspace se Sentinelem')
param workspaceId string

@description('Název diagnostic setting')
param settingName string = 'az2-activity-to-sentinel'

resource activity 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: settingName
  properties: {
    workspaceId: workspaceId
    logs: [for c in [
      'Administrative'
      'Security'
      'ServiceHealth'
      'Alert'
      'Recommendation'
      'Policy'
      'Autoscale'
      'ResourceHealth'
    ]: {
      category: c
      enabled: true
    }]
  }
}

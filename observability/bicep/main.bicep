// Mini-lab 7 (AZURE2, kapitola Provoz): action group, log search alert a alert processing rules.
// Nasazení do resource group s workspace z Workshopu 2 (Cloud Shell, Bash):
//   az deployment group create -g rg-sentinel-s01 -f main.bicep -p suffix=s01 emailAddress=vas.email@example.com
// Cena: log search alert s frekvencí 5 minut 1,50 USD měsíčně (účtuje se poměrně), e-maily do 1 000 měsíčně
// za 0 USD, action group a processing rules bez poplatku (Azure Retail Prices API, West Europe, 11/2026).

@description('Přípona účastníka, například s01')
param suffix string

@description('E-mail, na který přijde notifikace (váš vlastní, účet studentXX nemusí mít schránku)')
param emailAddress string

@description('Název existujícího Log Analytics workspace ve stejné resource group')
param workspaceName string = 'law-sentinel-${suffix}'

@description('Začátek přihlašovacího jména, jehož mazání alert hlídá (ve sdíleném předplatném jen vy)')
param callerPrefix string = 'student${substring(suffix, 1)}@'

@description('Region alert rule, stejný jako workspace')
param location string = resourceGroup().location

@description('Zapnout okno údržby (processing rule se suppression)')
param maintenanceEnabled bool = true

@description('Čas nasazení, od něj se počítá okno údržby. Nevyplňujte.')
param deployTime string = utcNow()

@description('Začátek okna údržby, formát yyyy-MM-ddTHH:mm:ss v pásmu maintenanceTimeZone. Výchozí je 35 minut po nasazení (pravidlo začne platit až do 30 minut).')
param maintenanceStart string = dateTimeAdd(deployTime, 'PT35M', 'yyyy-MM-ddTHH:mm:ss')

@description('Konec okna údržby, výchozí 3 hodiny po nasazení')
param maintenanceEnd string = dateTimeAdd(deployTime, 'PT3H', 'yyyy-MM-ddTHH:mm:ss')

@description('Časové pásmo okna údržby (Windows název)')
param maintenanceTimeZone string = 'UTC'

@description('Povinné tagy AcmeSoft')
param tags object = {
  CostCenter: 'CC-PLATFORM'
  Owner: 'platform@acmesoft.example'
  Environment: 'sandbox'
  Application: 'internal'
  DataClass: 'internal'
}

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: workspaceName
}

// Action group: kdo dostane notifikaci. Short name má nejvýš 12 znaků.
resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-ops-${suffix}'
  location: 'Global'
  tags: tags
  properties: {
    groupShortName: take('ops-${suffix}', 12)
    enabled: true
    emailReceivers: [
      {
        name: 'oncall'
        emailAddress: emailAddress
        useCommonAlertSchema: true
      }
    ]
  }
}

// Log search alert nad AzureActivity: úspěšné smazání prostředku vaším účtem.
resource alertDelete 'Microsoft.Insights/scheduledQueryRules@2023-12-01' = {
  name: 'alr-delete-${suffix}'
  location: location
  tags: tags
  properties: {
    displayName: 'alr-delete-${suffix}'
    description: 'Mini-lab 7: smazání prostředku účtem ${callerPrefix}. Runbook: observability/runbook-incident.md'
    severity: 3
    enabled: true
    scopes: [
      workspace.id
    ]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT30M' // Activity log dorazí za 3 až 20 minut, užší okno by událost mohlo minout
    criteria: {
      allOf: [
        {
          query: 'AzureActivity | where TimeGenerated > ago(30m) | where ingestion_time() > ago(6m) | where OperationNameValue endswith "/DELETE" | where ActivityStatusValue == "Success" | where Caller startswith "${callerPrefix}"'
          timeAggregation: 'Count'
          operator: 'GreaterThan'
          threshold: 0
          failingPeriods: {
            numberOfEvaluationPeriods: 1
            minFailingPeriodsToAlert: 1
          }
        }
      ]
    }
    autoMitigate: false
    actions: {
      actionGroups: [
        actionGroup.id
      ]
    }
  }
}

// Alert processing rule 1: okno údržby, odebere alertům pravidla alr-delete všechny action groups.
// Filtr na název pravidla chrání ostatní alerty v resource group (Sentinel, sdílené předplatné).
resource aprMaintenance 'Microsoft.AlertsManagement/actionRules@2021-08-08' = {
  name: 'apr-udrzba-${suffix}'
  location: 'Global'
  tags: tags
  properties: {
    description: 'Okno údržby: alerty vzniknou, ale bez notifikací'
    enabled: maintenanceEnabled
    scopes: [
      resourceGroup().id
    ]
    conditions: [
      {
        field: 'AlertRuleName'
        operator: 'Equals'
        values: [
          alertDelete.name
        ]
      }
    ]
    actions: [
      {
        actionType: 'RemoveAllActionGroups'
      }
    ]
    schedule: {
      effectiveFrom: maintenanceStart
      effectiveUntil: maintenanceEnd
      timeZone: maintenanceTimeZone
    }
  }
}

// Alert processing rule 2: všem alertům Sev0 a Sev1 v resource group přidá action group on-call.
resource aprSevere 'Microsoft.AlertsManagement/actionRules@2021-08-08' = {
  name: 'apr-sev01-${suffix}'
  location: 'Global'
  tags: tags
  properties: {
    description: 'Sev0 a Sev1 vždy i na on-call'
    enabled: true
    scopes: [
      resourceGroup().id
    ]
    conditions: [
      {
        field: 'Severity'
        operator: 'Equals'
        values: [
          'Sev0'
          'Sev1'
        ]
      }
    ]
    actions: [
      {
        actionType: 'AddActionGroups'
        actionGroupIds: [
          actionGroup.id
        ]
      }
    ]
  }
}

output actionGroupId string = actionGroup.id
output alertRuleId string = alertDelete.id

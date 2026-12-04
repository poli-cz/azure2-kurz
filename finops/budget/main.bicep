// Budget s action group pro resource group (Mini-lab 8, kapitola FinOps).
// Nasazení: az deployment group create -g rg-finops-s01 -f main.bicep -p suffix=s01 email=vas.email@example.com amount=10
targetScope = 'resourceGroup'

@description('Vaše přípona účastníka, například s01.')
param suffix string

@description('E-mail, na který chodí upozornění budgetu a action group.')
param email string

@description('Měsíční částka budgetu v měně, ve které je předplatné účtované.')
@minValue(1)
param amount int = 10

@description('Začátek budgetu, musí to být 1. den měsíce. Výchozí hodnota je aktuální měsíc.')
param startDate string = utcNow('yyyy-MM-01')

@description('Konec platnosti budgetu. Po něm se budget sám smaže.')
param endDate string = '2027-12-31'

@description('U předplatného mladšího 48 hodin nemusí jít budget založit. Hodnota false založí jen action group.')
param createBudget bool = true

// Action group: společná pro všechny budgety a alerty týmu
resource ag 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-finops-${suffix}'
  location: 'Global'
  properties: {
    groupShortName: take('finops${suffix}', 12)
    enabled: true
    emailReceivers: [
      {
        name: 'vlastnik'
        emailAddress: email
        useCommonAlertSchema: true
      }
    ]
  }
}

// Budget na resource group: 50 % a 100 % skutečných nákladů, 100 % prognózy
resource budget 'Microsoft.Consumption/budgets@2024-08-01' = if (createBudget) {
  name: 'budget-finops-${suffix}'
  properties: {
    category: 'Cost'
    amount: amount
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: startDate
      endDate: endDate
    }
    notifications: {
      actual50: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 50
        thresholdType: 'Actual'
        contactEmails: [
          email
        ]
      }
      actual100: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 100
        thresholdType: 'Actual'
        contactEmails: [
          email
        ]
        contactGroups: [
          ag.id
        ]
      }
      forecast100: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 100
        thresholdType: 'Forecasted'
        contactEmails: [
          email
        ]
      }
    }
  }
}

output budgetId string = createBudget ? budget.id : 'budget nezaložen'
output actionGroupId string = ag.id

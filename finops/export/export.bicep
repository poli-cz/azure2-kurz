// Denní export nákladů ve formátu FOCUS do storage accountu (oddíl Exports v Cost Management).
// Rozsah exportu je resource group, do které šablonu nasadíte. Nasazení:
//   az deployment group create -g rg-finops-s01 -f export.bicep -p suffix=s01
// Předpoklad: v předplatném je zaregistrovaný poskytovatel Microsoft.CostManagementExports
//   az provider register --namespace Microsoft.CostManagementExports
targetScope = 'resourceGroup'

@description('Vaše přípona účastníka, například s01.')
param suffix string

param location string = resourceGroup().location

@description('Formát souborů exportu.')
@allowed([
  'Csv'
  'Parquet'
])
param format string = 'Csv'

@description('Od kdy export běží (UTC). Výchozí je zítřek.')
param startDate string = dateTimeAdd(utcNow(), 'P1D', 'yyyy-MM-ddT00:00:00Z')

resource st 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: toLower('stfinopsexp${suffix}')
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Cool'
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    supportsHttpsTrafficOnly: true
  }
}

resource blob 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: st
  name: 'default'
}

resource container 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blob
  name: 'cost-exports'
}

resource focusExport 'Microsoft.CostManagement/exports@2025-03-01' = {
  name: 'focus-daily-${suffix}'
  properties: {
    format: format
    compressionMode: format == 'Csv' ? 'gzip' : 'snappy'
    partitionData: true
    dataOverwriteBehavior: 'OverwritePreviousReport'
    definition: {
      type: 'FocusCost'
      timeframe: 'MonthToDate'
      dataSet: {
        granularity: 'Daily'
        configuration: {
          dataVersion: '1.0'
        }
      }
    }
    deliveryInfo: {
      destination: {
        type: 'AzureBlob'
        resourceId: st.id
        container: container.name
        rootFolderPath: 'focus'
      }
    }
    schedule: {
      status: 'Active'
      recurrence: 'Daily'
      recurrencePeriod: {
        from: startDate
        to: '2027-12-31T00:00:00Z'
      }
    }
  }
}

output storageAccount string = st.name

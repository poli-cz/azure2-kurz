// Krok 1 Workshopu 1: hierarchie management groups.
// Spuštění v Cloud Shellu (s01 nahraďte svou příponou):
//   az deployment mg create --management-group-id AZ2-s01 --location westeurope \
//     --name ws1-hierarchy --template-file 01-hierarchy.bicep --parameters suffix=s01
targetScope = 'managementGroup'

@description('Vaše přípona, například s01')
param suffix string

var prefix = 'az2-${suffix}'

module hierarchy 'modules/mg-hierarchy.bicep' = {
  name: 'ws1-mg-${suffix}'
  params: {
    prefix: prefix
    parentMgId: managementGroup().name
  }
}

output managementGroups array = hierarchy.outputs.managementGroups

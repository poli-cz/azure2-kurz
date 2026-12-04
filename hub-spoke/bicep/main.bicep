// Hub-spoke AcmeSoft pro cvičení AZURE2 (kapitola IaC, volitelný lab).
// Nasazení na úrovni předplatného: resource groups, hub, spoky ERP, e-shop a data, obousměrný peering.
// Firewall je vypnutý přepínač (deployFirewall = false). Gateway se nenasazuje, GatewaySubnet je jen připravená.
//
//   az deployment sub what-if  --location westeurope --template-file main.bicep --parameters main.bicepparam
//   az deployment sub create   --location westeurope --template-file main.bicep --parameters main.bicepparam
targetScope = 'subscription'

@description('Přípona účastníka, například s01')
param suffix string

@description('Region (cvičení West Europe)')
@allowed([
  'westeurope'
  'northeurope'
])
param location string = 'westeurope'

@description('Krátký kód regionu do názvů')
param regionCode string = 'weu'

@description('Sdílené předplatné: název vaší jediné resource group. Prázdné = vytvoří se RG pro hub a každý spoke.')
param singleResourceGroup string = ''

@description('Nasadit Azure Firewall a výchozí trasu spoků přes něj (drahé, v tréninku jen ukázka lektora)')
param deployFirewall bool = false

@description('E-mail týmu do tagu Owner')
param ownerEmail string

@description('Prostředí do tagu Environment')
@allowed([
  'prod'
  'dev'
  'test'
  'sandbox'
])
param environment string = 'prod'

@description('Spoky podle adresního plánu AcmeSoft')
param spokes array = [
  {
    app: 'erp'
    costCenter: 'CC-ERP'
    dataClass: 'confidential'
    addressPrefix: '10.1.0.0/16'
    subnets: [
      { name: 'snet-app', prefix: '10.1.0.0/24', nsg: true, routeTable: true }
      { name: 'snet-pep', prefix: '10.1.1.0/24', nsg: true, routeTable: false }
    ]
  }
  {
    app: 'eshop'
    costCenter: 'CC-ESHOP'
    dataClass: 'internal'
    addressPrefix: '10.2.0.0/16'
    subnets: [
      { name: 'snet-app', prefix: '10.2.0.0/24', nsg: true, routeTable: true }
      { name: 'snet-pep', prefix: '10.2.1.0/24', nsg: true, routeTable: false }
    ]
  }
  {
    app: 'data'
    costCenter: 'CC-DATA'
    dataClass: 'confidential'
    addressPrefix: '10.3.0.0/16'
    subnets: [
      { name: 'snet-pep', prefix: '10.3.0.0/24', nsg: true, routeTable: false }
    ]
  }
]

var shared = !empty(singleResourceGroup)

// Povinné tagy AcmeSoft pro každý spoke (stejné na RG i na zdrojích)
var spokeTags = [for s in spokes: {
  CostCenter: s.costCenter
  Owner: ownerEmail
  Environment: environment
  Application: s.app
  DataClass: s.dataClass
}]
var hubRgName = shared ? singleResourceGroup : 'rg-hub-${environment}-${regionCode}-${suffix}'
var hubVnetName = 'vnet-hub-${regionCode}-${suffix}'

var hubTags = {
  CostCenter: 'CC-PLATFORM'
  Owner: ownerEmail
  Environment: environment
  Application: 'internal'
  DataClass: 'internal'
}

// Hub podle ACMESOFT.md: 10.0.0.0/22, firewall bude mít první volnou adresu 10.0.0.4
var hubSubnets = [
  { name: 'AzureFirewallSubnet', prefix: '10.0.0.0/26', nsg: false, routeTable: false }
  { name: 'GatewaySubnet', prefix: '10.0.0.64/27', nsg: false, routeTable: false }
  { name: 'AzureBastionSubnet', prefix: '10.0.0.128/26', nsg: false, routeTable: false }
  { name: 'snet-dns-in', prefix: '10.0.1.0/28', nsg: true, routeTable: false }
  { name: 'snet-dns-out', prefix: '10.0.1.16/28', nsg: true, routeTable: false }
]

resource hubRg 'Microsoft.Resources/resourceGroups@2025-04-01' = if (!shared) {
  name: hubRgName
  location: location
  tags: hubTags
}

resource spokeRgs 'Microsoft.Resources/resourceGroups@2025-04-01' = [for (s, i) in spokes: if (!shared) {
  name: 'rg-${s.app}-${environment}-${regionCode}-${suffix}'
  location: location
  tags: spokeTags[i]
}]

module hub 'modules/vnet.bicep' = {
  name: 'hub-vnet'
  scope: resourceGroup(hubRgName)
  dependsOn: [
    hubRg
  ]
  params: {
    name: hubVnetName
    location: location
    addressPrefix: '10.0.0.0/22'
    subnets: hubSubnets
    tags: hubTags
  }
}

module fw 'modules/firewall.bicep' = if (deployFirewall) {
  name: 'hub-firewall'
  scope: resourceGroup(hubRgName)
  params: {
    name: 'afw-hub-${regionCode}-${suffix}'
    location: location
    hubVnetName: hub.outputs.name
    tags: hubTags
  }
}

module rts 'modules/route-table.bicep' = [for (s, i) in spokes: if (deployFirewall) {
  name: 'udr-${s.app}'
  scope: resourceGroup(shared ? singleResourceGroup : 'rg-${s.app}-${environment}-${regionCode}-${suffix}')
  dependsOn: [
    spokeRgs[i]
  ]
  params: {
    name: 'udr-${s.app}-${environment}-${regionCode}-${suffix}'
    location: location
    firewallPrivateIp: deployFirewall ? fw!.outputs.privateIp : ''
    tags: spokeTags[i]
  }
}]

module spokeVnets 'modules/vnet.bicep' = [for (s, i) in spokes: {
  name: 'spoke-${s.app}'
  scope: resourceGroup(shared ? singleResourceGroup : 'rg-${s.app}-${environment}-${regionCode}-${suffix}')
  dependsOn: [
    spokeRgs[i]
  ]
  params: {
    name: 'vnet-${s.app}-${environment}-${regionCode}-${suffix}'
    location: location
    addressPrefix: s.addressPrefix
    subnets: s.subnets
    routeTableId: deployFirewall ? rts[i]!.outputs.id : ''
    tags: spokeTags[i]
  }
}]

// Peering hub → spoke (v RG hubu) a spoke → hub (v RG spoku).
// batchSize(1): změny peeringů na téže síti hubu po jedné, jinak hrozí AnotherOperationInProgress.
@batchSize(1)
module hubToSpoke 'modules/peering.bicep' = [for (s, i) in spokes: {
  name: 'peer-hub-to-${s.app}'
  scope: resourceGroup(hubRgName)
  params: {
    localVnetName: hub.outputs.name
    remoteVnetId: spokeVnets[i].outputs.id
    name: 'peer-hub-to-${s.app}'
    allowForwardedTraffic: true
  }
}]

module spokeToHub 'modules/peering.bicep' = [for (s, i) in spokes: {
  name: 'peer-${s.app}-to-hub'
  scope: resourceGroup(shared ? singleResourceGroup : 'rg-${s.app}-${environment}-${regionCode}-${suffix}')
  params: {
    localVnetName: spokeVnets[i].outputs.name
    remoteVnetId: hub.outputs.id
    name: 'peer-${s.app}-to-hub'
    allowForwardedTraffic: true
  }
}]

output hubVnetId string = hub.outputs.id
output spokeVnetIds array = [for (s, i) in spokes: spokeVnets[i].outputs.id]
output firewallPrivateIp string = deployFirewall ? fw!.outputs.privateIp : 'firewall nenasazen'

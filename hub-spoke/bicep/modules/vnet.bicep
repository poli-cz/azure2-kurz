// Jedna virtuální síť s podsítěmi. Podsítě jsou privátní (bez výchozího odchozího přístupu do internetu).
// Podsíť s nsg: true dostane vlastní NSG, s routeTableId výchozí trasu přes firewall v hubu.

@description('Název sítě, například vnet-erp-prod-weu-s01')
param name string

@description('Region')
param location string = resourceGroup().location

@description('Adresní rozsah sítě, například 10.1.0.0/16')
param addressPrefix string

@description('Podsítě: [{ name, prefix, nsg (bool), routeTable (bool) }]')
param subnets array

@description('ID tabulky tras pro podsítě s routeTable: true (prázdné = bez UDR)')
param routeTableId string = ''

@description('Povinné tagy AcmeSoft')
param tags object

// NSG jen pro podsítě, které ho smějí mít (AzureFirewallSubnet a GatewaySubnet NSG mít nesmějí)
resource nsgs 'Microsoft.Network/networkSecurityGroups@2025-05-01' = [for s in subnets: if (s.nsg) {
  name: 'nsg-${replace(name, 'vnet-', '')}-${s.name}'
  location: location
  tags: tags
  properties: {
    securityRules: []
  }
}]

resource vnet 'Microsoft.Network/virtualNetworks@2025-05-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressPrefix
      ]
    }
    subnets: [for (s, i) in subnets: {
      name: s.name
      properties: {
        addressPrefix: s.prefix
        defaultOutboundAccess: false
        networkSecurityGroup: s.nsg ? { id: nsgs[i].id } : null
        routeTable: (s.routeTable && !empty(routeTableId)) ? { id: routeTableId } : null
      }
    }]
  }
}

output id string = vnet.id
output name string = vnet.name

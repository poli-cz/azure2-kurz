// Azure Firewall Standard s politikou v hubu. VYPNUTO ve výchozím stavu (deployFirewall = false):
// stojí řádově stovky USD měsíčně a v tréninkovém prostředí ho blokuje pojistka lektora (jen ukázka lektora).

param name string
param location string = resourceGroup().location
param hubVnetName string
param tags object

resource hub 'Microsoft.Network/virtualNetworks@2025-05-01' existing = {
  name: hubVnetName
}

resource pip 'Microsoft.Network/publicIPAddresses@2025-05-01' = {
  name: 'pip-${name}'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  zones: [
    '1'
    '2'
    '3'
  ]
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource policy 'Microsoft.Network/firewallPolicies@2025-05-01' = {
  name: 'afwp-${replace(name, 'afw-', '')}'
  location: location
  tags: tags
  properties: {
    sku: {
      tier: 'Standard'
    }
    threatIntelMode: 'Deny'
  }
}

// Threat intelligence je v režimu Deny nastavená ve firewallové politice výše (vlastnost firewallu se s politikou nepoužívá).
resource afw 'Microsoft.Network/azureFirewalls@2025-05-01' = {
  // checkov:skip=CKV_AZURE_216:Threat intel mode Deny je ve firewall policy, Checkov hledá vlastnost přímo na firewallu
  name: name
  location: location
  tags: tags
  zones: [
    '1'
    '2'
    '3'
  ]
  properties: {
    sku: {
      name: 'AZFW_VNet'
      tier: 'Standard'
    }
    firewallPolicy: {
      id: policy.id
    }
    ipConfigurations: [
      {
        name: 'ipconfig'
        properties: {
          subnet: {
            id: '${hub.id}/subnets/AzureFirewallSubnet'
          }
          publicIPAddress: {
            id: pip.id
          }
        }
      }
    ]
  }
}

output privateIp string = afw.properties.ipConfigurations[0].properties.privateIPAddress

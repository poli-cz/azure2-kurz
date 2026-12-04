// Peering z lokální sítě do vzdálené. Peering je vždy jednosměrný, proto se nasazuje dvakrát (hub→spoke a spoke→hub).

@description('Název lokální sítě v této resource group')
param localVnetName string

@description('ID vzdálené sítě')
param remoteVnetId string

@description('Název peeringu, například peer-hub-to-erp')
param name string

@description('Povolit provoz přeposlaný firewallem (pro spoky true, aby šly odpovědi přes firewall)')
param allowForwardedTraffic bool = true

resource local 'Microsoft.Network/virtualNetworks@2025-05-01' existing = {
  name: localVnetName
}

resource peering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2025-05-01' = {
  parent: local
  name: name
  properties: {
    remoteVirtualNetwork: {
      id: remoteVnetId
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: allowForwardedTraffic
    allowGatewayTransit: false
    useRemoteGateways: false
  }
}

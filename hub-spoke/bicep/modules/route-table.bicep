// Tabulka tras pro spoky: výchozí trasa 0.0.0.0/0 na privátní IP firewallu v hubu (10.0.0.4).
// Nasazuje se jen při deployFirewall = true, jinak by trasa vedla do prázdna.

param name string
param location string = resourceGroup().location
param firewallPrivateIp string
param tags object

resource rt 'Microsoft.Network/routeTables@2025-05-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    disableBgpRoutePropagation: true
    routes: [
      {
        name: 'default-via-firewall'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
    ]
  }
}

output id string = rt.id

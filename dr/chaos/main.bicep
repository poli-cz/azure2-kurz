// Mini-lab 9: levný cíl (VNet a NSG) a klasický experiment Chaos Studia, který na 10 minut vypne výchozí DNS Azure.
// Nasazení do resource group ve West Europe:
//   az group create -n rg-chaos-s01 -l westeurope
//   az deployment group create -g rg-chaos-s01 -f main.bicep -p main.bicepparam
// Nasazení poruchu nespustí. Experiment spustíte v portálu (Chaos Studio > Experiments > Start) nebo přes az rest.

@description('Přípona účastníka, například s01.')
param suffix string = 's01'

@description('Region cíle a experimentu. Klasické experimenty jdou založit ve West Europe, v North Europe ne.')
param location string = resourceGroup().location

@description('Rozsah adres testovací sítě (nekoliduje s adresním plánem AcmeSoft).')
param addressPrefix string = '10.50.0.0/24'

@description('Délka poruchy ve formátu ISO 8601.')
param duration string = 'PT10M'

var networkContributorRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4d97b98b-1d4f-4787-a291-c67834d212e7')

// ---------- levný cíl: NSG přiřazená k subnetu (NSG a VNet se neplatí) ----------
resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-app-${suffix}'
  location: location
  properties: {
    securityRules: []
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-chaos-${suffix}'
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-app'
        properties: {
          addressPrefix: cidrSubnet(addressPrefix, 26, 0)
          defaultOutboundAccess: false
          networkSecurityGroup: {
            id: nsg.id
          }
        }
      }
    ]
  }
}

// ---------- target a capability: povolení, že Chaos Studio smí na tuto NSG působit a čím ----------
resource target 'Microsoft.Chaos/targets@2024-01-01' = {
  name: 'Microsoft-NetworkSecurityGroup'
  location: location
  scope: nsg
  properties: {}

  resource securityRule 'capabilities' = {
    name: 'SecurityRule-1.0'
  }
}

// ---------- experiment: jeden krok, jedna větev, jedna porucha ----------
resource experiment 'Microsoft.Chaos/experiments@2024-01-01' = {
  name: 'exp-dns-${suffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    selectors: [
      {
        id: 'nsg'
        type: 'List'
        targets: [
          {
            type: 'ChaosTarget'
            id: target.id
          }
        ]
      }
    ]
    steps: [
      {
        name: 'Vypadek DNS'
        branches: [
          {
            name: 'NSG'
            actions: [
              {
                type: 'continuous'
                name: 'urn:csci:microsoft:networkSecurityGroup:securityRule/1.0'
                selectorId: 'nsg'
                duration: duration
                parameters: [
                  { key: 'name', value: 'chaos_dns' }
                  { key: 'direction', value: 'Outbound' }
                  { key: 'action', value: 'Deny' }
                  { key: 'protocol', value: 'Any' }
                  { key: 'priority', value: '100' }
                  { key: 'sourceAddresses', value: '["*"]' }
                  { key: 'sourcePortRanges', value: '["*"]' }
                  // výchozí DNS Azure (168.63.129.16) obyčejné pravidlo nezastaví, jen service tag AzurePlatformDNS
                  { key: 'destinationAddresses', value: '["AzurePlatformDNS"]' }
                  { key: 'destinationPortRanges', value: '["53"]' }
                ]
              }
            ]
          }
        ]
      }
    ]
  }
  dependsOn: [
    target::securityRule
  ]
}

// ---------- identita experimentu smí měnit jen tuto jednu NSG ----------
resource netContribOnNsg 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(nsg.id, experiment.id, 'network-contributor')
  scope: nsg
  properties: {
    principalId: experiment.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: networkContributorRoleId
  }
}

output experimentName string = experiment.name
output experimentPrincipalId string = experiment.identity.principalId
output nsgName string = nsg.name

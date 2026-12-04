// Přiřazení zákazu veřejných IP na management group Corp.
targetScope = 'managementGroup'

@description('ID definice acme-deny-public-ip (uložené na vaší AZ2-sXX)')
param denyPublicIpDefinitionId string

@description('Default = vynucovat, DoNotEnforce = jen vyhodnocovat')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'Default'

resource corpDenyPip 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'corp-deny-pip'
  properties: {
    displayName: 'Corp – zákaz veřejných IP'
    policyDefinitionId: denyPublicIpDefinitionId
    enforcementMode: enforcementMode
    nonComplianceMessages: [
      {
        message: 'V Corp landing zone nejsou veřejné IP adresy povolené. Použijte Private Endpoint nebo publikaci přes hub. Výjimku schvaluje platformní tým.'
      }
    ]
  }
}

output assignmentId string = corpDenyPip.id

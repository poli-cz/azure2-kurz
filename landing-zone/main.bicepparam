// Parametry pro 02-policies.bicep. Příponu s01 nahraďte svou.
using '02-policies.bicep'

param suffix = 's01'
param location = 'westeurope'
param allowedLocations = [
  'westeurope'
  'northeurope'
]
param costCenterDefault = 'CC-UNASSIGNED'
param enforcementMode = 'Default'

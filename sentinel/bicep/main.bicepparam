using 'main.bicep'

// Změňte na své číslo účtu (student01 → s01)
param suffix = 's01'
// Volitelné: object ID service principalu Azure Security Insights, jinak Playbook permissions v portálu
param sentinelPrincipalId = ''

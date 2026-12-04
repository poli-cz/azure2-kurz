// Parametry pro účastníka s01. Zkopírujte a přepište příponu a e-mail.
using 'main.bicep'

param suffix = 's01'
param location = 'westeurope'
param ownerEmail = 'platforma@acmesoft.example'
param environment = 'prod'

// Sdílené předplatné: vyplňte název své resource group, jinak nechte prázdné
param singleResourceGroup = ''

// Firewall jen jako ukázka lektora; v tréninkovém předplatném nasazení zablokuje policy
param deployFirewall = false

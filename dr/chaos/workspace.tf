# Volitelná část C Mini-labu 9: Chaos Studio Workspace nad resource group rg-chaos-<přípona>.
# Workspaces jdou vytvořit jen v několika regionech, z regionů kurzu jen v North Europe. Cíl může zůstat ve West Europe.
# Nejdřív ověřte, že předplatné typ workspaces nabízí:
#   az provider show -n Microsoft.Chaos --query "resourceTypes[].resourceType" -o tsv
#   terraform apply -var suffix=s01 -var create_workspace=true
# Nasazení běh nespustí. Scénář DNS Outage spustíte v portálu (Chaos Studio > Workspaces > Scenarios).
# azurerm workspaces zatím nezná, proto azapi a preview API ze stránky Microsoft Learn (Chaos Studio scenarios).

resource "azapi_resource" "workspace" {
  count     = var.create_workspace ? 1 : 0
  type      = "Microsoft.Chaos/workspaces@2026-08-01-preview"
  name      = "chaos-dr-${var.suffix}"
  parent_id = data.azurerm_resource_group.lab.id
  location  = var.workspace_location

  identity {
    type = "SystemAssigned"
  }

  body = {
    properties = {
      scopes = [data.azurerm_resource_group.lab.id]
    }
  }

  schema_validation_enabled = false
  response_export_values    = ["identity.principalId"]
}

# Reader na scope: bez něj workspace nic neobjeví a knihovna scénářů zůstane prázdná.
resource "azurerm_role_assignment" "ws_reader" {
  count                = var.create_workspace ? 1 : 0
  scope                = data.azurerm_resource_group.lab.id
  role_definition_name = "Reader"
  principal_id         = azapi_resource.workspace[0].identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Network Contributor jen na testovanou NSG: akce Apply NSG rule nesmí zasáhnout nic jiného.
resource "azurerm_role_assignment" "ws_nsg" {
  count                = var.create_workspace ? 1 : 0
  scope                = azurerm_network_security_group.app.id
  role_definition_name = "Network Contributor"
  principal_id         = azapi_resource.workspace[0].identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

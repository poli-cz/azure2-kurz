output "experiment_name" {
  value = azurerm_chaos_studio_experiment.dns.name
}

output "experiment_principal_id" {
  value = local.exp_principal_id
}

output "nsg_name" {
  value = azurerm_network_security_group.app.name
}

output "workspace_name" {
  value = var.create_workspace ? azapi_resource.workspace[0].name : null
}

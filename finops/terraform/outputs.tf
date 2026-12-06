output "policy_assignment_id" {
  value = azurerm_resource_group_policy_assignment.inherit_tag.id
}

output "action_group_id" {
  value = azurerm_monitor_action_group.finops.id
}

output "budget_id" {
  value = var.create_budget ? azurerm_consumption_budget_resource_group.finops[0].id : "budget nezaložen (create_budget = false)"
}

output "export_storage_account" {
  value = var.create_export ? azurerm_storage_account.export[0].name : "export nezaložen (create_export = false)"
}

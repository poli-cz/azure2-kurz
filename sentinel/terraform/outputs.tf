output "workspace_id" {
  description = "Resource ID workspace se Sentinelem"
  value       = local.workspace_id
}

output "playbook_principal_id" {
  description = "Object ID managed identity playbooku"
  value       = azapi_resource.playbook.identity[0].principal_id
}

output "rule_id" {
  description = "Resource ID analytického pravidla"
  value       = azurerm_sentinel_alert_rule_scheduled.nsg.id
}

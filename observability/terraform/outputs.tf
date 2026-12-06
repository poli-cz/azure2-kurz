output "action_group_id" {
  value = azurerm_monitor_action_group.ops.id
}

output "alert_rule_id" {
  value = azurerm_monitor_scheduled_query_rules_alert_v2.delete.id
}

output "maintenance_window" {
  value = "${azurerm_monitor_alert_processing_rule_suppression.maintenance.schedule[0].effective_from} až ${azurerm_monitor_alert_processing_rule_suppression.maintenance.schedule[0].effective_until} (${var.maintenance_time_zone})"
}

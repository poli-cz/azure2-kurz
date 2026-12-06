output "baseline_assignment_id" {
  value = azurerm_management_group_policy_assignment.baseline.id
}

output "corp_assignment_id" {
  value = azurerm_management_group_policy_assignment.corp_deny_pip.id
}

output "assignment_principal_id" {
  description = "Identita přiřazení baseline, má role Tag Contributor a Contributor"
  value       = azurerm_management_group_policy_assignment.baseline.identity[0].principal_id
}

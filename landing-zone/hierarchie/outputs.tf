output "management_groups" {
  description = "Názvy šesti nových skupin"
  value = concat(
    [for mg in azurerm_management_group.patro1 : mg.name],
    [for mg in azurerm_management_group.landingzones : mg.name],
  )
}

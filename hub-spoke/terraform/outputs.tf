output "hub_vnet_id" {
  value = module.hub.id
}

output "spoke_vnet_ids" {
  value = { for app, m in module.spoke : app => m.id }
}

output "firewall_private_ip" {
  value = var.deploy_firewall ? azurerm_firewall.hub[0].ip_configuration[0].private_ip_address : "firewall nenasazen"
}

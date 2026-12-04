# Jedna virtuální síť s podsítěmi. Podsítě jsou privátní (default_outbound_access_enabled = false).
# Podsíť s nsg = true dostane vlastní NSG, s route_table = true tabulku tras (když je zadaná).

resource "azurerm_virtual_network" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.address_prefix]
  tags                = var.tags
}

resource "azurerm_subnet" "this" {
  # Checkov nevyhodnotí for_each s filtrem u asociace NSG níže (falešný nález u snet-dns-*).
  # Že má každá běžná podsíť NSG, ověřuje conftest nad plánem: policy-as-code/conftest/policy/network.rego
  #checkov:skip=CKV2_AZURE_31:NSG připojuje asociace s filtrem, ověřuje conftest nad plánem
  for_each                        = var.subnets
  name                            = each.key
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [each.value.prefix]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "this" {
  for_each            = { for k, v in var.subnets : k => v if v.nsg }
  name                = "nsg-${replace(var.name, "vnet-", "")}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each                  = azurerm_network_security_group.this
  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = each.value.id
}

resource "azurerm_subnet_route_table_association" "this" {
  for_each       = var.use_route_table ? { for k, v in var.subnets : k => v if v.route_table } : {}
  subnet_id      = azurerm_subnet.this[each.key].id
  route_table_id = var.route_table_id
}

# Hub-spoke AcmeSoft pro cvičení AZURE2 (kapitola 06, volitelný lab). Hlavní varianta kurzu, ../bicep je jen srovnání.
# Firewall je vypnutý přepínač (deploy_firewall = false). Gateway se nenasazuje, GatewaySubnet je jen připravená.

locals {
  shared      = var.single_resource_group != ""
  hub_rg_name = local.shared ? var.single_resource_group : "rg-hub-${var.environment}-${var.region_code}-${var.suffix}"

  hub_tags = {
    CostCenter  = "CC-PLATFORM"
    Owner       = var.owner_email
    Environment = var.environment
    Application = "internal"
    DataClass   = "internal"
  }

  spoke_tags = {
    for app, s in var.spokes : app => {
      CostCenter  = s.cost_center
      Owner       = var.owner_email
      Environment = var.environment
      Application = app
      DataClass   = s.data_class
    }
  }

  spoke_rg_names = {
    for app, s in var.spokes : app => local.shared ? var.single_resource_group : "rg-${app}-${var.environment}-${var.region_code}-${var.suffix}"
  }

  # Hub podle ACMESOFT.md: 10.0.0.0/22, firewall dostane první volnou adresu 10.0.0.4
  # Firewall Basic potřebuje navíc AzureFirewallManagementSubnet, zakládá se jen se zapnutým firewallem
  hub_subnets = merge({
    AzureFirewallSubnet = { prefix = "10.0.0.0/26", nsg = false, route_table = false }
    GatewaySubnet       = { prefix = "10.0.0.64/27", nsg = false, route_table = false }
    AzureBastionSubnet  = { prefix = "10.0.0.128/26", nsg = false, route_table = false }
    snet-dns-in         = { prefix = "10.0.1.0/28", nsg = true, route_table = false }
    snet-dns-out        = { prefix = "10.0.1.16/28", nsg = true, route_table = false }
    }, var.deploy_firewall ? {
    AzureFirewallManagementSubnet = { prefix = "10.0.0.192/26", nsg = false, route_table = false }
  } : {})
}

# Resource groups (ve sdíleném předplatném se nevytvářejí, použije se vaše existující)
resource "azurerm_resource_group" "hub" {
  count    = local.shared ? 0 : 1
  name     = local.hub_rg_name
  location = var.location
  tags     = local.hub_tags
}

resource "azurerm_resource_group" "spoke" {
  for_each = local.shared ? {} : var.spokes
  name     = local.spoke_rg_names[each.key]
  location = var.location
  tags     = local.spoke_tags[each.key]
}

module "hub" {
  source              = "./modules/vnet"
  name                = "vnet-hub-${var.region_code}-${var.suffix}"
  resource_group_name = local.hub_rg_name
  location            = var.location
  address_prefix      = "10.0.0.0/22"
  subnets             = local.hub_subnets
  tags                = local.hub_tags

  depends_on = [azurerm_resource_group.hub]
}

# Firewall: vypnutý přepínač. Při true se nasadí Azure Firewall Basic s politikou (AcmeSoft, ACMESOFT.md)
# a spoky dostanou výchozí trasu 0.0.0.0/0 přes jeho privátní IP. Basic má druhou veřejnou IP pro správu.
resource "azurerm_public_ip" "afw" {
  for_each            = var.deploy_firewall ? toset(["hub", "mgmt"]) : toset([])
  name                = "pip-afw-${each.key}-${var.region_code}-${var.suffix}"
  resource_group_name = local.hub_rg_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.hub_tags
}

resource "azurerm_firewall_policy" "hub" {
  count                    = var.deploy_firewall ? 1 : 0
  name                     = "afwp-hub-${var.region_code}-${var.suffix}"
  resource_group_name      = local.hub_rg_name
  location                 = var.location
  sku                      = "Basic"
  threat_intelligence_mode = "Alert" # Basic umí threat intelligence jen v režimu Alert
  tags                     = local.hub_tags
}

resource "azurerm_firewall" "hub" {
  count               = var.deploy_firewall ? 1 : 0
  name                = "afw-hub-${var.region_code}-${var.suffix}"
  resource_group_name = local.hub_rg_name
  location            = var.location
  sku_name            = "AZFW_VNet"
  sku_tier            = "Basic"
  firewall_policy_id  = azurerm_firewall_policy.hub[0].id
  zones               = ["1", "2", "3"]
  tags                = local.hub_tags

  ip_configuration {
    name                 = "ipconfig"
    subnet_id            = module.hub.subnet_ids["AzureFirewallSubnet"]
    public_ip_address_id = azurerm_public_ip.afw["hub"].id
  }

  management_ip_configuration {
    name                 = "mgmt"
    subnet_id            = module.hub.subnet_ids["AzureFirewallManagementSubnet"]
    public_ip_address_id = azurerm_public_ip.afw["mgmt"].id
  }
}

resource "azurerm_route_table" "spoke" {
  for_each                      = var.deploy_firewall ? var.spokes : {}
  name                          = "udr-${each.key}-${var.environment}-${var.region_code}-${var.suffix}"
  resource_group_name           = local.spoke_rg_names[each.key]
  location                      = var.location
  bgp_route_propagation_enabled = false
  tags                          = local.spoke_tags[each.key]

  route {
    name                   = "default-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub[0].ip_configuration[0].private_ip_address
  }

  depends_on = [azurerm_resource_group.spoke]
}

module "spoke" {
  source              = "./modules/vnet"
  for_each            = var.spokes
  name                = "vnet-${each.key}-${var.environment}-${var.region_code}-${var.suffix}"
  resource_group_name = local.spoke_rg_names[each.key]
  location            = var.location
  address_prefix      = each.value.address_prefix
  subnets             = { for n, s in each.value.subnets : n => { prefix = s.prefix, nsg = true, route_table = s.route_table } }
  use_route_table     = var.deploy_firewall
  route_table_id      = var.deploy_firewall ? azurerm_route_table.spoke[each.key].id : null
  tags                = local.spoke_tags[each.key]

  depends_on = [azurerm_resource_group.spoke]
}

# Peering je jednosměrný: hub → spoke a spoke → hub
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  for_each                     = var.spokes
  name                         = "peer-hub-to-${each.key}"
  resource_group_name          = local.hub_rg_name
  virtual_network_name         = module.hub.name
  remote_virtual_network_id    = module.spoke[each.key].id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  for_each                     = var.spokes
  name                         = "peer-${each.key}-to-hub"
  resource_group_name          = local.spoke_rg_names[each.key]
  virtual_network_name         = module.spoke[each.key].name
  remote_virtual_network_id    = module.hub.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

# Mini-lab 9: levný cíl (VNet a NSG) a klasický experiment Chaos Studia, který na 10 minut odřízne síť od DNS resolveru v hubu.
# Resource group rg-chaos-<přípona> založí nasad.sh (nebo krok 1 zadání), Terraform do ní jen nasazuje.
#   cd dr/chaos-tf
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
#   terraform init
#   terraform apply -var suffix=s01
# Nasazení poruchu nespustí. Experiment spustíte v portálu (Chaos Studio > Experiments > Start) nebo přes az rest.

data "azurerm_resource_group" "lab" {
  name = "rg-chaos-${var.suffix}"
}

# ---------- levný cíl: NSG přiřazená k subnetu (NSG a VNet se neplatí) ----------
resource "azurerm_network_security_group" "app" {
  name                = "nsg-app-${var.suffix}"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.lab.name
}

resource "azurerm_virtual_network" "chaos" {
  name                = "vnet-chaos-${var.suffix}"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = [var.address_prefix]
  # síť se ptá DNS resolveru AcmeSoft v hubu (inbound endpoint 10.0.1.4), jeho výpadek experiment simuluje
  dns_servers = ["10.0.1.4"]
}

resource "azurerm_subnet" "app" {
  name                            = "snet-app"
  resource_group_name             = data.azurerm_resource_group.lab.name
  virtual_network_name            = azurerm_virtual_network.chaos.name
  address_prefixes                = [cidrsubnet(var.address_prefix, 2, 0)]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

# ---------- target a capability: povolení, že Chaos Studio smí na tuto NSG působit a čím ----------
resource "azurerm_chaos_studio_target" "nsg" {
  location           = var.location
  target_resource_id = azurerm_network_security_group.app.id
  target_type        = "Microsoft-NetworkSecurityGroup"
}

resource "azurerm_chaos_studio_capability" "rule" {
  chaos_studio_target_id = azurerm_chaos_studio_target.nsg.id
  capability_type        = "SecurityRule-1.0"
}

# ---------- experiment: jeden krok, jedna větev, jedna porucha ----------
resource "azurerm_chaos_studio_experiment" "dns" {
  name                = "exp-dns-${var.suffix}"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.lab.name

  identity {
    type = "SystemAssigned"
  }

  selectors {
    name                    = "nsg"
    chaos_studio_target_ids = [azurerm_chaos_studio_target.nsg.id]
  }

  steps {
    name = "Vypadek DNS"
    branch {
      name = "NSG"
      actions {
        action_type   = "continuous"
        urn           = azurerm_chaos_studio_capability.rule.urn
        selector_name = "nsg"
        duration      = var.duration
        parameters = {
          name             = "chaos_dns"
          direction        = "Outbound"
          action           = "Deny"
          protocol         = "Any"
          priority         = "100"
          sourceAddresses  = "[\"*\"]"
          sourcePortRanges = "[\"*\"]"
          # DNS resolver v hubu; service tag (třeba AzurePlatformDNS) porucha nepřijme, chce IP adresy nebo rozsahy
          destinationAddresses  = "[\"10.0.1.4\"]"
          destinationPortRanges = "[\"53\"]"
        }
      }
    }
  }
}

locals {
  exp_principal_id = azurerm_chaos_studio_experiment.dns.identity[0].principal_id
}

# ---------- identita experimentu smí měnit jen tuto jednu NSG ----------
resource "azurerm_role_assignment" "nsg" {
  scope                = azurerm_network_security_group.app.id
  role_definition_name = "Network Contributor"
  principal_id         = local.exp_principal_id
  principal_type       = "ServicePrincipal"
}

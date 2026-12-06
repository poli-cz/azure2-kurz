# Mini-lab 8: dědění tagu, action group a budget na resource group rg-finops-sXX.
# Resource group s povinnými tagy založí krok 1 zadání (az group create), tady se jen načte.
#   terraform init
#   terraform apply -var suffix=s01 -var email=vas.email@example.com

data "azurerm_resource_group" "finops" {
  name = "rg-finops-${var.suffix}"
}

locals {
  # Budget musí začínat 1. dnem měsíce, bere se aktuální měsíc v době prvního nasazení.
  start_of_month = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp())
}

# Dědění tagu: vestavěná politika "Inherit a tag from the resource group if missing" (efekt Modify)
resource "azurerm_resource_group_policy_assignment" "inherit_tag" {
  name                 = "inherit-app-${var.suffix}"
  display_name         = "Dědění tagu ${var.tag_name} z resource group (${var.suffix})"
  resource_group_id    = data.azurerm_resource_group.finops.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070"
  location             = data.azurerm_resource_group.finops.location

  parameters = jsonencode({
    tagName = { value = var.tag_name }
  })

  # Tag na zdroj zapisuje identita přiřazení, ne vy.
  identity {
    type = "SystemAssigned"
  }
}

# Contributor uvádí vestavěná politika v roleDefinitionIds
resource "azurerm_role_assignment" "inherit_tag" {
  scope                = data.azurerm_resource_group.finops.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_resource_group_policy_assignment.inherit_tag.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Action group: společná pro budgety a alerty týmu
resource "azurerm_monitor_action_group" "finops" {
  name                = "ag-finops-${var.suffix}"
  resource_group_name = data.azurerm_resource_group.finops.name
  short_name          = substr("finops${var.suffix}", 0, 12)

  email_receiver {
    name                    = "vlastnik"
    email_address           = var.email
    use_common_alert_schema = true
  }
}

# Budget na resource group: 50 % a 100 % skutečných nákladů, 100 % prognózy
resource "azurerm_consumption_budget_resource_group" "finops" {
  count             = var.create_budget ? 1 : 0
  name              = "budget-finops-${var.suffix}"
  resource_group_id = data.azurerm_resource_group.finops.id
  amount            = var.amount
  time_grain        = "Monthly"

  time_period {
    start_date = local.start_of_month
    end_date   = var.end_date
  }

  notification {
    enabled        = true
    operator       = "GreaterThanOrEqualTo"
    threshold      = 50
    threshold_type = "Actual"
    contact_emails = [var.email]
  }

  notification {
    enabled        = true
    operator       = "GreaterThanOrEqualTo"
    threshold      = 100
    threshold_type = "Actual"
    contact_emails = [var.email]
    contact_groups = [azurerm_monitor_action_group.finops.id]
  }

  notification {
    enabled        = true
    operator       = "GreaterThanOrEqualTo"
    threshold      = 100
    threshold_type = "Forecasted"
    contact_emails = [var.email]
  }

  lifecycle {
    # timestamp() se mění při každém plánu, začátek budgetu má zůstat první měsíc
    ignore_changes = [time_period]
  }
}

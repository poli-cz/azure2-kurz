# Mini-lab 7 (AZURE2, kapitola Provoz): action group, log search alert a dvě alert processing rules.
# Nasazení z kořene repa v Cloud Shellu (Bash):
#   cd observability/terraform
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
#   terraform init
#   terraform apply -var suffix=s01 -var email_address=vas.email@example.com
# Cena: log search alert s frekvencí 5 minut 1,50 USD měsíčně (účtuje se poměrně), e-maily do 1 000 měsíčně
# za 0 USD, action group a processing rules bez poplatku (Azure Retail Prices API, West Europe, 11/2026).

locals {
  rg_name       = var.resource_group_name != "" ? var.resource_group_name : "rg-sentinel-${var.suffix}"
  ws_name       = var.workspace_name != "" ? var.workspace_name : "law-sentinel-${var.suffix}"
  caller_prefix = var.caller_prefix != "" ? var.caller_prefix : "student${substr(var.suffix, 1, -1)}@"

  # Okno údržby začne 35 minut po nasazení (pravidlo začne platit až do 30 minut) a skončí po 3 hodinách.
  maintenance_start = formatdate("YYYY-MM-DD'T'hh:mm:ss", timeadd(timestamp(), "35m"))
  maintenance_end   = formatdate("YYYY-MM-DD'T'hh:mm:ss", timeadd(timestamp(), "3h"))
}

data "azurerm_resource_group" "lab" {
  name = local.rg_name
}

data "azurerm_log_analytics_workspace" "lab" {
  name                = local.ws_name
  resource_group_name = local.rg_name
}

# Action group: kdo dostane oznámení. Short name má nejvýš 12 znaků.
resource "azurerm_monitor_action_group" "ops" {
  name                = "ag-ops-${var.suffix}"
  resource_group_name = local.rg_name
  short_name          = substr("ops-${var.suffix}", 0, 12)
  tags                = var.tags

  email_receiver {
    name                    = "oncall"
    email_address           = var.email_address
    use_common_alert_schema = true
  }
}

# Log search alert nad AzureActivity: úspěšné smazání prostředku vaším účtem.
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "delete" {
  name                = "alr-delete-${var.suffix}"
  display_name        = "alr-delete-${var.suffix}"
  description         = "Mini-lab 7: smazání prostředku účtem ${local.caller_prefix}. Runbook: observability/runbook-incident.md"
  resource_group_name = local.rg_name
  location            = data.azurerm_log_analytics_workspace.lab.location
  scopes              = [data.azurerm_log_analytics_workspace.lab.id]
  severity            = 3
  enabled             = true

  evaluation_frequency = "PT5M"
  window_duration      = "PT30M" # Activity log dorazí za 3 až 20 minut, užší okno by událost mohlo minout

  criteria {
    query                   = "AzureActivity | where TimeGenerated > ago(30m) | where ingestion_time() > ago(6m) | where OperationNameValue endswith \"/DELETE\" | where ActivityStatusValue == \"Success\" | where Caller startswith \"${local.caller_prefix}\""
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0

    failing_periods {
      number_of_evaluation_periods             = 1
      minimum_failing_periods_to_trigger_alert = 1
    }
  }

  auto_mitigation_enabled = false # druhý test musí vytvořit nový alert

  action {
    action_groups = [azurerm_monitor_action_group.ops.id]
  }

  tags = var.tags
}

# Alert processing rule 1: okno údržby. Alerty pravidla alr-delete vzniknou, ale bez oznámení.
# Filtr na název pravidla chrání ostatní alerty v resource group (Sentinel, sdílené předplatné).
resource "azurerm_monitor_alert_processing_rule_suppression" "maintenance" {
  name                = "apr-udrzba-${var.suffix}"
  resource_group_name = local.rg_name
  scopes              = [data.azurerm_resource_group.lab.id]
  description         = "Okno údržby: alerty vzniknou, ale bez notifikací"
  enabled             = var.maintenance_enabled

  condition {
    alert_rule_name {
      operator = "Equals"
      values   = [azurerm_monitor_scheduled_query_rules_alert_v2.delete.name]
    }
  }

  schedule {
    effective_from  = local.maintenance_start
    effective_until = local.maintenance_end
    time_zone       = var.maintenance_time_zone
  }

  tags = var.tags

  # Čas se počítá při prvním nasazení, další apply okno neposouvá.
  lifecycle {
    ignore_changes = [schedule]
  }
}

# Alert processing rule 2: všem alertům Sev0 a Sev1 v resource group přidá action group on-call.
resource "azurerm_monitor_alert_processing_rule_action_group" "severe" {
  name                 = "apr-sev01-${var.suffix}"
  resource_group_name  = local.rg_name
  scopes               = [data.azurerm_resource_group.lab.id]
  description          = "Sev0 a Sev1 vždy i na on-call"
  add_action_group_ids = [azurerm_monitor_action_group.ops.id]

  condition {
    severity {
      operator = "Equals"
      values   = ["Sev0", "Sev1"]
    }
  }

  tags = var.tags
}

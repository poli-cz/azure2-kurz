# Workshop 2 (AZURE2): workspace s Microsoft Sentinelem, Activity log předplatného, analytické pravidlo,
# playbook (playbook.tf) a automation rule. Resource group rg-sentinel-<suffix> musí existovat (krok 1 zadání).
#   cd sentinel/terraform
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
#   terraform init
#   terraform apply -var suffix=s01

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

data "azurerm_resource_group" "rg" {
  name = "rg-sentinel-${var.suffix}"
}

locals {
  workspace_name = "law-sentinel-${var.suffix}"
  playbook_name  = "logic-az2-incident-comment-${var.suffix}"
  # dotaz pravidla ze sdíleného souboru (fileexists jen kvůli kontrole složky mimo repo)
  rule_query_file = "${path.module}/../kql/nsg-open-mgmt-port.kql"
  rule_query      = fileexists(local.rule_query_file) ? file(local.rule_query_file) : "AzureActivity | take 0"
  workspace_id    = var.create_workspace ? azurerm_log_analytics_workspace.law[0].id : data.azurerm_log_analytics_workspace.law[0].id
}

# ---------- krok 1: workspace a Microsoft Sentinel ----------
resource "azurerm_log_analytics_workspace" "law" {
  count               = var.create_workspace ? 1 : 0
  name                = local.workspace_name
  location            = var.location
  resource_group_name = data.azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 90
  tags                = var.tags
}

resource "azurerm_sentinel_log_analytics_workspace_onboarding" "sentinel" {
  count        = var.create_workspace ? 1 : 0
  workspace_id = azurerm_log_analytics_workspace.law[0].id
}

# workspace založený v portálu (create_workspace = false)
data "azurerm_log_analytics_workspace" "law" {
  count               = var.create_workspace ? 0 : 1
  name                = local.workspace_name
  resource_group_name = data.azurerm_resource_group.rg.name
}

# ---------- krok 2: Activity log předplatného do workspace ----------
# Předplatné má nejvýš 5 diagnostic settings. Nastavení leží na předplatném, smazání resource group ho neodstraní.
resource "azurerm_monitor_diagnostic_setting" "activity" {
  count                      = var.activity_log ? 1 : 0
  name                       = "az2-activity-${var.suffix}"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = local.workspace_id

  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "ServiceHealth", "Alert", "Recommendation", "Policy", "Autoscale", "ResourceHealth"]
    content {
      category = enabled_log.value
    }
  }
}

# ---------- krok 3: analytické pravidlo ----------
# Dotaz se čte ze souboru v kql/, aby deck, zadání i pravidlo měly stejný text.
resource "azurerm_sentinel_alert_rule_scheduled" "nsg" {
  name                       = "bf168646-78f8-45da-ba9c-58a14704456e" # stejné ID jako sentinel/az/pravidlo-nsg.json
  log_analytics_workspace_id = local.workspace_id
  display_name               = "AZ2 – NSG otevírá port správy z internetu"
  description                = "Nové nebo změněné příchozí pravidlo NSG povoluje port 22 nebo 3389 ze zdroje Internet, * nebo 0.0.0.0/0."
  severity                   = "Medium"
  enabled                    = true
  query                      = local.rule_query
  query_frequency            = "PT5M"
  query_period               = "PT30M"
  trigger_operator           = "GreaterThan"
  trigger_threshold          = 0
  suppression_enabled        = false
  suppression_duration       = "PT1H"
  tactics                    = ["InitialAccess", "DefenseEvasion"]
  techniques                 = ["T1133", "T1562"]

  entity_mapping {
    entity_type = "Account"
    field_mapping {
      identifier  = "FullName"
      column_name = "Caller"
    }
  }
  entity_mapping {
    entity_type = "IP"
    field_mapping {
      identifier  = "Address"
      column_name = "CallerIpAddress"
    }
  }
  entity_mapping {
    entity_type = "AzureResource"
    field_mapping {
      identifier  = "ResourceId"
      column_name = "NsgRule"
    }
  }

  event_grouping {
    aggregation_method = "SingleAlert"
  }

  incident {
    create_incident_enabled = true
    grouping {
      enabled                 = true
      lookback_duration       = "PT1H"
      entity_matching_method  = "AllEntities"
      reopen_closed_incidents = false
    }
  }

  depends_on = [azurerm_sentinel_log_analytics_workspace_onboarding.sentinel]
}

# ---------- krok 4: oprávnění ----------
# Identita playbooku smí přidávat komentáře k incidentům
resource "azurerm_role_assignment" "playbook_responder" {
  scope                = data.azurerm_resource_group.rg.id
  role_definition_name = "Microsoft Sentinel Responder"
  principal_id         = azapi_resource.playbook.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Sentinel smí spouštět playbooky v resource group (Playbook permissions v portálu)
resource "azurerm_role_assignment" "sentinel_automation" {
  count                = var.sentinel_principal_id == "" ? 0 : 1
  scope                = data.azurerm_resource_group.rg.id
  role_definition_name = "Microsoft Sentinel Automation Contributor"
  principal_id         = var.sentinel_principal_id
  principal_type       = "ServicePrincipal"
}

# ---------- krok 5: automation rule ----------
resource "azurerm_sentinel_automation_rule" "nsg" {
  name                       = "d2de1e2a-cb9c-4af2-a663-133ae1a6ffd7" # stejné ID jako postup v az
  log_analytics_workspace_id = local.workspace_id
  display_name               = "AZ2 – tag a komentář k incidentu NSG"
  order                      = 1
  enabled                    = true
  triggers_on                = "Incidents"
  triggers_when              = "Created"

  condition_json = jsonencode([{
    conditionType = "Property"
    conditionProperties = {
      propertyName   = "IncidentRelatedAnalyticRuleIds"
      operator       = "Contains"
      propertyValues = [azurerm_sentinel_alert_rule_scheduled.nsg.id]
    }
  }])

  action_incident {
    order  = 1
    labels = ["az2-nsg-mgmt-port"]
  }

  action_playbook {
    order        = 2
    logic_app_id = azapi_resource.playbook.id
    tenant_id    = data.azurerm_client_config.current.tenant_id
  }

  depends_on = [azurerm_role_assignment.playbook_responder, azurerm_role_assignment.sentinel_automation]
}

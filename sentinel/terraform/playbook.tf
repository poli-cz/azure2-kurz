# Playbook Microsoft Sentinelu: Logic App (Consumption) se spouštěčem „Microsoft Sentinel incident“,
# která k incidentu přidá komentář. Přihlašuje se managed identity, žádné heslo ani tajemství.
# Logic App a API připojení jsou přes azapi, protože azurerm neumí připojení s managed identity
# (parameterValueType Alternative). Vzor: oficiální šablony v github.com/Azure/Azure-Sentinel (SentinelSOARessentials).

locals {
  connection_name = "azuresentinel-${local.playbook_name}"
  managed_api_id  = "${data.azurerm_subscription.current.id}/providers/Microsoft.Web/locations/${var.location}/managedApis/azuresentinel"
  connection_ref  = "@parameters('$connections')['azuresentinel']['connectionId']"
}

resource "azapi_resource" "connection" {
  type                      = "Microsoft.Web/connections@2016-06-01"
  name                      = local.connection_name
  parent_id                 = data.azurerm_resource_group.rg.id
  location                  = var.location
  tags                      = var.tags
  schema_validation_enabled = false # parameterValueType a kind ve schématu API chybí

  body = {
    kind = "V1"
    properties = {
      displayName           = local.connection_name
      customParameterValues = {}
      parameterValueType    = "Alternative"
      api = {
        id = local.managed_api_id
      }
    }
  }
}

resource "azapi_resource" "playbook" {
  type      = "Microsoft.Logic/workflows@2019-05-01"
  name      = local.playbook_name
  parent_id = data.azurerm_resource_group.rg.id
  location  = var.location
  tags      = merge(var.tags, { "hidden-SentinelTemplateName" = "AZ2-incident-comment" })

  identity {
    type = "SystemAssigned"
  }

  body = {
    properties = {
      state = "Enabled"
      definition = {
        "$schema"      = "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#"
        contentVersion = "1.0.0.0"
        parameters = {
          "$connections" = {
            defaultValue = {}
            type         = "Object"
          }
        }
        triggers = {
          Microsoft_Sentinel_incident = {
            type = "ApiConnectionWebhook"
            inputs = {
              body = {
                callback_url = "@{listCallbackUrl()}"
              }
              host = {
                connection = {
                  name = local.connection_ref
                }
              }
              path = "/incident-creation"
            }
          }
        }
        actions = {
          "Add_comment_to_incident_(V3)" = {
            runAfter = {}
            type     = "ApiConnection"
            inputs = {
              body = {
                incidentArmId = "@triggerBody()?['object']?['id']"
                message       = "<p>Playbook AZ2: incident @{triggerBody()?['object']?['properties']?['incidentNumber']} (@{triggerBody()?['object']?['properties']?['severity']}) převzat automaticky. Postup: ověřte autora změny (Caller), pravidlo NSG odstraňte nebo omezte na IP správy a výsledek zapište do komentáře.</p>"
              }
              host = {
                connection = {
                  name = local.connection_ref
                }
              }
              method = "post"
              path   = "/Incidents/Comment"
            }
          }
        }
        outputs = {}
      }
      parameters = {
        "$connections" = {
          value = {
            azuresentinel = {
              connectionId   = azapi_resource.connection.id
              connectionName = local.connection_name
              id             = local.managed_api_id
              connectionProperties = {
                authentication = {
                  type = "ManagedServiceIdentity"
                }
              }
            }
          }
        }
      }
    }
  }
}

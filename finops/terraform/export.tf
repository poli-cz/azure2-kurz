# Pro zájemce: storage account a denní export nákladů resource group ve formátu FOCUS.
#   az provider register --namespace Microsoft.CostManagementExports   (jednou za předplatné)
#   terraform apply -var suffix=s01 -var email=vas.email@example.com -var create_export=true
# První soubor se v kontejneru objeví až další den.

resource "azurerm_storage_account" "export" {
  count                           = var.create_export ? 1 : 0
  name                            = lower("stfinopsexp${var.suffix}")
  resource_group_name             = data.azurerm_resource_group.finops.name
  location                        = data.azurerm_resource_group.finops.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  access_tier                     = "Cool"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  https_traffic_only_enabled      = true
}

resource "azurerm_storage_container" "export" {
  count              = var.create_export ? 1 : 0
  name               = "cost-exports"
  storage_account_id = azurerm_storage_account.export[0].id
}

resource "azurerm_resource_group_cost_management_export" "focus" {
  count                        = var.create_export ? 1 : 0
  name                         = "focus-daily-${var.suffix}"
  resource_group_id            = data.azurerm_resource_group.finops.id
  recurrence_type              = "Daily"
  recurrence_period_start_date = formatdate("YYYY-MM-DD'T'00:00:00Z", timeadd(timestamp(), "24h"))
  recurrence_period_end_date   = var.end_date
  file_format                  = "Parquet"

  export_data_storage_location {
    container_id     = azurerm_storage_container.export[0].id
    root_folder_path = "focus"
  }

  export_data_options {
    type       = "FocusCost"
    time_frame = "MonthToDate"
  }

  lifecycle {
    ignore_changes = [recurrence_period_start_date]
  }
}

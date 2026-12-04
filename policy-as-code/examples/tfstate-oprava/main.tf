# OPRAVA: účet úložiště pro Terraform state podle pravidel AcmeSoft.
# Přístup jen přes Entra ID (RBAC Storage Blob Data Contributor), bez klíčů, bez anonymního čtení,
# verze a soft delete blobů pro návrat ke starší verzi stavu, GRS kvůli obnově.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  features {}
  storage_use_azuread = true
}

locals {
  tags = {
    CostCenter  = "CC-PLATFORM"
    Owner       = "platforma@acmesoft.example"
    Environment = "prod"
    Application = "internal"
    DataClass   = "confidential"
  }
}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-tfstate-weu-s01"
  location = "westeurope"
  tags     = local.tags
}

# Trivy používá vlastní komentáře pro výjimky (stejné důvody jako u Checkov níže)
#trivy:ignore:AZU-0012 Veřejný endpoint nutný pro GitHub-hosted runner; přístup jen přes Entra ID bez klíčů
#trivy:ignore:AZU-0057 Logování řeší diagnostic settings na úrovni účtu (kapitola 07)
#trivy:ignore:AZU-0060 CMK pro stav není požadavek AcmeSoft, stačí klíče platformy
resource "azurerm_storage_account" "tfstate" {
  #checkov:skip=CKV_AZURE_33:Queue service se nepoužívá, logování front není potřeba
  #checkov:skip=CKV2_AZURE_1:CMK pro stav není požadavek AcmeSoft, stačí klíče platformy
  #checkov:skip=CKV2_AZURE_33:Private Endpoint je v lab zbytečný; v produkci ano (pak i public_network_access_enabled = false)
  #checkov:skip=CKV_AZURE_59:Veřejný endpoint nutný pro GitHub-hosted runner; přístup jen přes Entra ID bez klíčů
  name                              = "sttfstateweus01"
  resource_group_name               = azurerm_resource_group.tfstate.name
  location                          = azurerm_resource_group.tfstate.location
  account_tier                      = "Standard"
  account_replication_type          = "GRS"
  min_tls_version                   = "TLS1_2"
  allow_nested_items_to_be_public   = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  default_to_oauth_authentication   = true
  infrastructure_encryption_enabled = true
  tags                              = local.tags

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  sas_policy {
    expiration_period = "01.00:00:00"
  }
}

resource "azurerm_storage_container" "tfstate" {
  #checkov:skip=CKV2_AZURE_21:Logování čtení blobů řeší diagnostic settings na úrovni účtu (kapitola 07)
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

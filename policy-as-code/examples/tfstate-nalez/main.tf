# NÁLEZ: účet úložiště pro Terraform state tak, jak ho často někdo „rychle naklikne“ a přepíše do kódu.
# Checkov a Trivy tady najdou několik problémů; opravená verze je v ../tfstate-oprava/main.tf.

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
}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-tfstate-weu-s01"
  location = "westeurope"
}

resource "azurerm_storage_account" "tfstate" {
  name                     = "sttfstateweus01"
  resource_group_name      = azurerm_resource_group.tfstate.name
  location                 = azurerm_resource_group.tfstate.location
  account_tier             = "Standard"
  account_replication_type = "LRS"

  allow_nested_items_to_be_public = true
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "blob"
}

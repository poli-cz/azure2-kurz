# Lab 10: Foundry resource, projekt a nasazený model. Spuštění je v labs/10-foundry.md (oddíl Řešení).
# Stav zůstává lokálně v této složce, lab je krátký a dělá ho jeden člověk.

terraform {
  required_version = ">= 1.9"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

# ID předplatného z proměnné prostředí ARM_SUBSCRIPTION_ID
provider "azurerm" {
  features {}
}

variable "nazev" {
  description = "Jméno Foundry resource, je i v adrese služby a musí být jedinečné na celém světě"
  type        = string
}

variable "skupina" {
  description = "Existující resource group, například rg-foundry-s01"
  type        = string
}

variable "region" {
  type    = string
  default = "westeurope"
}

variable "model" {
  type    = string
  default = "gpt-6-luna"
}

variable "verze" {
  type    = string
  default = "2026-09-22"
}

variable "kapacita" {
  description = "Tisíce tokenů za minutu"
  type        = number
  default     = 10
}

resource "azurerm_cognitive_account" "foundry" {
  name                       = var.nazev
  resource_group_name        = var.skupina
  location                   = var.region
  kind                       = "AIServices"
  sku_name                   = "S0"
  custom_subdomain_name      = var.nazev
  project_management_enabled = true
  local_auth_enabled         = false

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cognitive_account_project" "projekt" {
  name                 = "proj-asistent"
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  location             = var.region

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cognitive_deployment" "model" {
  name                   = "${var.model}-dz"
  cognitive_account_id   = azurerm_cognitive_account.foundry.id
  rai_policy_name        = "Microsoft.DefaultV2"
  version_upgrade_option = "OnceCurrentVersionExpired"

  model {
    format  = "OpenAI"
    name    = var.model
    version = var.verze
  }

  sku {
    name     = "DataZoneStandard"
    capacity = var.kapacita
  }

  depends_on = [azurerm_cognitive_account_project.projekt]
}

output "endpoint" {
  value = lookup(azurerm_cognitive_account_project.projekt.endpoints, "AI Foundry API", "")
}

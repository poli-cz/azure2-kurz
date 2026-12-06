terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
  # Stav zůstává lokálně v této složce (terraform.tfstate). Pro workshop to stačí,
  # úklid ho po smazání zdrojů odstraní (labs/05-workshop2-sentinel/uklid.sh).
}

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
  # Stav zůstává lokálně v Cloud Shellu (terraform.tfstate v této složce), na cvičení to stačí.
}

# azurerm vyžaduje ID předplatného: export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
provider "azurerm" {
  features {}
}

provider "azapi" {}

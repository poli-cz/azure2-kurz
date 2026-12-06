terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
  # Stav zůstává místně v této složce (terraform.tfstate v Cloud Shellu), stačí na jedno cvičení.
}

# azurerm chce ID předplatného, i když tu vznikají jen management groups:
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
provider "azurerm" {
  features {}
}

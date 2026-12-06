terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  # Mini-lab 8 drží stav lokálně v Cloud Shellu (terraform.tfstate v této složce).
  # Pro trvalé nasazení použijte backend azurerm jako v hub-spoke/terraform.
}

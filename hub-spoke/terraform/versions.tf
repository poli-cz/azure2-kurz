terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  # Stav v Azure Storage, přihlášení přes Entra ID (žádný access key).
  # Hodnoty doplní soubor backend.hcl:  terraform init -backend-config=backend.hcl
  backend "azurerm" {}
}

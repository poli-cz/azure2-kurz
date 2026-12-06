# azurerm potřebuje ID předplatného v proměnné prostředí ARM_SUBSCRIPTION_ID
# (Cloud Shell: export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)).
provider "azurerm" {
  features {}
}

provider "azapi" {}

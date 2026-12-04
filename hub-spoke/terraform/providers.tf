# azurerm 4.x vyžaduje ID předplatného: proměnná prostředí ARM_SUBSCRIPTION_ID
# (Cloud Shell: export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)).
provider "azurerm" {
  features {}
  storage_use_azuread = true
}

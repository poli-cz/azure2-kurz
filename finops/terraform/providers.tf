# Předplatné bere provider z ARM_SUBSCRIPTION_ID:
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
provider "azurerm" {
  features {}

  # Providery registruje lektor předem, účastník s rolí jen na resource group by registraci neprošel.
  resource_provider_registrations = "none"
}

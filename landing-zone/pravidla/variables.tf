variable "suffix" {
  description = "Vaše přípona, například s01"
  type        = string

  validation {
    condition     = can(regex("^s[0-9]{2}$", var.suffix))
    error_message = "Přípona má tvar s01, s02 …"
  }
}

variable "location" {
  description = "Region managed identity přiřazení (Modify ji potřebuje)"
  type        = string
  default     = "westeurope"
}

variable "allowed_locations" {
  description = "Povolené regiony AcmeSoft"
  type        = list(string)
  default     = ["westeurope", "northeurope"]
}

variable "cost_center_default" {
  description = "Hodnota CostCenter pro resource groups bez tagu"
  type        = string
  default     = "CC-UNASSIGNED"
}

variable "diagnostic_resource_types" {
  description = "Typy zdrojů, u kterých se audituje diagnostické nastavení"
  type        = list(string)
  default     = ["Microsoft.KeyVault/vaults", "Microsoft.Network/networkSecurityGroups"]
}

variable "enforce" {
  description = "true = vynucovat (Default), false = jen vyhodnocovat (DoNotEnforce, bezpečné zavedení)"
  type        = bool
  default     = true
}

variable "policies_dir" {
  description = "Složka s definicemi politik v JSON (jediný zdroj pravdy pro obě varianty), relativně k této složce"
  type        = string
  default     = "../policies"
}

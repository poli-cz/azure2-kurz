variable "suffix" {
  description = "Přípona účastníka, například s01."
  type        = string
}

variable "location" {
  description = "Region cíle a experimentu. Klasické experimenty jdou založit ve West Europe, v North Europe ne."
  type        = string
  default     = "westeurope"
}

variable "address_prefix" {
  description = "Rozsah adres testovací sítě (nekoliduje s adresním plánem AcmeSoft)."
  type        = string
  default     = "10.50.0.0/24"
}

variable "duration" {
  description = "Délka poruchy ve formátu ISO 8601."
  type        = string
  default     = "PT10M"
}

variable "create_workspace" {
  description = "Volitelná část C: Chaos Studio Workspace v North Europe nad stejnou resource group (preview API)."
  type        = bool
  default     = false
}

variable "workspace_location" {
  description = "Region workspace, z regionů kurzu jde jen North Europe."
  type        = string
  default     = "northeurope"
}

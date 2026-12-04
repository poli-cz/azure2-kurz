variable "suffix" {
  description = "Přípona účastníka, například s01"
  type        = string
}

variable "location" {
  description = "Region (cvičení West Europe)"
  type        = string
  default     = "westeurope"

  validation {
    condition     = contains(["westeurope", "northeurope"], var.location)
    error_message = "AcmeSoft používá jen West Europe a North Europe."
  }
}

variable "region_code" {
  description = "Krátký kód regionu do názvů"
  type        = string
  default     = "weu"
}

variable "environment" {
  description = "Prostředí do tagu Environment"
  type        = string
  default     = "prod"
}

variable "owner_email" {
  description = "E-mail týmu do tagu Owner"
  type        = string
}

variable "single_resource_group" {
  description = "Sdílené předplatné: název vaší existující resource group. Prázdné = vytvoří se RG pro hub a každý spoke."
  type        = string
  default     = ""
}

variable "deploy_firewall" {
  description = "Nasadit Azure Firewall a výchozí trasu spoků přes něj (drahé, v tréninku jen ukázka lektora)"
  type        = bool
  default     = false
}

variable "spokes" {
  description = "Spoky podle adresního plánu AcmeSoft"
  type = map(object({
    cost_center    = string
    data_class     = string
    address_prefix = string
    subnets = map(object({
      prefix      = string
      route_table = bool
    }))
  }))
  default = {
    erp = {
      cost_center    = "CC-ERP"
      data_class     = "confidential"
      address_prefix = "10.1.0.0/16"
      subnets = {
        snet-app = { prefix = "10.1.0.0/24", route_table = true }
        snet-pep = { prefix = "10.1.1.0/24", route_table = false }
      }
    }
    eshop = {
      cost_center    = "CC-ESHOP"
      data_class     = "internal"
      address_prefix = "10.2.0.0/16"
      subnets = {
        snet-app = { prefix = "10.2.0.0/24", route_table = true }
        snet-pep = { prefix = "10.2.1.0/24", route_table = false }
      }
    }
    data = {
      cost_center    = "CC-DATA"
      data_class     = "confidential"
      address_prefix = "10.3.0.0/16"
      subnets = {
        snet-pep = { prefix = "10.3.0.0/24", route_table = false }
      }
    }
  }
}

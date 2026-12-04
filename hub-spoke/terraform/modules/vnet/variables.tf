variable "name" {
  description = "Název sítě, například vnet-erp-prod-weu-s01"
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "address_prefix" {
  description = "Adresní rozsah sítě, například 10.1.0.0/16"
  type        = string
}

variable "subnets" {
  description = "Podsítě: název => { prefix, nsg, route_table }"
  type = map(object({
    prefix      = string
    nsg         = bool
    route_table = bool
  }))
}

variable "route_table_id" {
  description = "ID tabulky tras pro podsítě s route_table = true (null = bez UDR)"
  type        = string
  default     = null
}

variable "use_route_table" {
  description = "Připojit tabulku tras (známé už při plánu, proto bool a ne test na null)"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Povinné tagy AcmeSoft"
  type        = map(string)
}

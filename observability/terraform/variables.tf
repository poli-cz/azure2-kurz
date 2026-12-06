variable "suffix" {
  description = "Přípona účastníka, například s01."
  type        = string
}

variable "email_address" {
  description = "E-mail, na který přijde notifikace (váš vlastní, účet studentXX nemusí mít schránku)."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group s workspace z Workshopu 2. Prázdné = rg-sentinel-<přípona>."
  type        = string
  default     = ""
}

variable "workspace_name" {
  description = "Existující Log Analytics workspace v té resource group. Prázdné = law-sentinel-<přípona>."
  type        = string
  default     = ""
}

variable "caller_prefix" {
  description = "Začátek přihlašovacího jména, jehož mazání alert hlídá. Prázdné = studentNN@ odvozené z přípony."
  type        = string
  default     = ""
}

variable "maintenance_enabled" {
  description = "Zapnout okno údržby (processing rule, které ztlumí oznámení)."
  type        = bool
  default     = true
}

variable "maintenance_time_zone" {
  description = "Časové pásmo okna údržby (Windows název)."
  type        = string
  default     = "UTC"
}

variable "tags" {
  description = "Povinné tagy AcmeSoft."
  type        = map(string)
  default = {
    CostCenter  = "CC-PLATFORM"
    Owner       = "platform@acmesoft.example"
    Environment = "sandbox"
    Application = "internal"
    DataClass   = "internal"
  }
}

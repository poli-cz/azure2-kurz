variable "suffix" {
  description = "Vaše přípona účastníka, například s01."
  type        = string
}

variable "email" {
  description = "E-mail, na který chodí upozornění budgetu a action group."
  type        = string
}

variable "amount" {
  description = "Měsíční částka budgetu v měně, ve které je předplatné účtované."
  type        = number
  default     = 10
}

variable "tag_name" {
  description = "Tag, který zdroje dědí z resource group."
  type        = string
  default     = "Application"
}

variable "create_budget" {
  description = "U předplatného mladšího 48 hodin nemusí jít budget založit. Hodnota false založí jen action group a politiku."
  type        = bool
  default     = true
}

variable "create_export" {
  description = "Denní export nákladů ve formátu FOCUS (Pro zájemce). Potřebuje provider Microsoft.CostManagementExports."
  type        = bool
  default     = false
}

variable "end_date" {
  description = "Konec platnosti budgetu a exportu."
  type        = string
  default     = "2027-12-31T00:00:00Z"
}

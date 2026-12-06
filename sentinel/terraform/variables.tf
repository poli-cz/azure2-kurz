variable "suffix" {
  description = "Přípona účastníka, například s01"
  type        = string
}

variable "location" {
  description = "Region workspace a playbooku"
  type        = string
  default     = "westeurope"
}

variable "create_workspace" {
  description = "true = Terraform založí workspace a zapne Sentinel. false = použije workspace, který jste založili v portálu (kroky 1 a 2 zadání)."
  type        = bool
  default     = true
}

variable "activity_log" {
  description = "Založit diagnostic setting předplatného, který posílá Activity log do workspace (konektor Azure Activity bez Azure Policy)"
  type        = bool
  default     = true
}

variable "sentinel_principal_id" {
  description = "Object ID service principalu Azure Security Insights (az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv). Prázdné = Playbook permissions nastavíte v portálu."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Povinné tagy AcmeSoft"
  type        = map(string)
  default = {
    CostCenter  = "CC-PLATFORM"
    Owner       = "platform@acmesoft.example"
    Environment = "sandbox"
    Application = "internal"
    DataClass   = "internal"
  }
}

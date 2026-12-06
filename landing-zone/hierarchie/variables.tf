variable "suffix" {
  description = "Vaše přípona, například s01"
  type        = string

  validation {
    condition     = can(regex("^s[0-9]{2}$", var.suffix))
    error_message = "Přípona má tvar s01, s02 …"
  }
}

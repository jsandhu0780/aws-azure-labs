variable "name_prefix" {
  description = "Lowercase letters/digits only (storage account rule), e.g. skytechep01dev"
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{3,17}$", var.name_prefix))
    error_message = "Use 3-17 lowercase letters or digits (Key Vault and storage account names must stay within 24 characters)."
  }
}

variable "primary_location" {
  type    = string
  default = "canadacentral"
}

variable "replica_location" {
  type    = string
  default = "canadaeast"
}

variable "primary_redundancy" {
  description = "LRS for dev, ZRS for prod (Canada Central has availability zones)"
  type        = string
  default     = "LRS"
}

variable "replica_redundancy" {
  description = "Canada East has no availability zones, so LRS"
  type        = string
  default     = "LRS"
}

variable "alert_email" {
  type = string
}

variable "allowed_ips" {
  description = "Public IPs (no /32) allowed through the storage and Key Vault firewalls, e.g. your office and the machine running Terraform"
  type        = list(string)
  default     = []
}

variable "network_default_action" {
  description = "Deny = firewall on (production). Allow only for troubleshooting."
  type        = string
  default     = "Deny"
}

variable "enable_private_endpoints" {
  description = "Create a VNet, private DNS zone and private endpoints for both accounts"
  type        = bool
  default     = false
}

variable "vnet_cidr" {
  type    = string
  default = "10.42.0.0/24"
}

variable "soft_delete_days" {
  type    = number
  default = 14
}

variable "immutability_days" {
  description = "Version-level WORM retention on the replica account"
  type        = number
  default     = 30
}

variable "immutability_state" {
  description = "Unlocked (can be shortened/removed) or Locked (irreversible; use only in prod after testing)"
  type        = string
  default     = "Unlocked"
  validation {
    condition     = contains(["Unlocked", "Locked", "Disabled"], var.immutability_state)
    error_message = "Must be Unlocked, Locked or Disabled."
  }
}

variable "archive_after_days" {
  type    = number
  default = 30
}

variable "delete_versions_after_days" {
  type    = number
  default = 365
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "monthly_budget_cad" {
  description = "Budget on the resource group, in the billing currency"
  type        = number
  default     = 15
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "grant_break_glass_owner" {
  description = "Dev/demo only: allow the operator to remove unlocked WORM policies for teardown"
  type        = bool
  default     = false
}

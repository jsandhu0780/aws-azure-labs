terraform {
  required_version = ">= 1.5"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.9, < 5.0" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
    time    = { source = "hashicorp/time", version = "~> 0.11" }
  }
}

variable "env" { type = string }
variable "alert_email" { type = string }
variable "allowed_ips" {
  type    = list(string)
  default = []
}
variable "primary_redundancy" { type = string }
variable "immutability_days" { type = number }
variable "immutability_state" { type = string }
variable "enable_private_endpoints" { type = bool }
variable "grant_break_glass_owner" { type = bool }
variable "monthly_budget_cad" { type = number }

# Subscription comes from ARM_SUBSCRIPTION_ID (scripts set it).
provider "azurerm" {
  storage_use_azuread = true # shared keys are disabled on the accounts
  features {
    key_vault {
      purge_soft_delete_on_destroy = false # purge protection is on
    }
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

module "storage" {
  source = "../../modules/azure-storage-replication"

  name_prefix              = "skytechep01${var.env}"
  alert_email              = var.alert_email
  allowed_ips              = var.allowed_ips
  primary_redundancy       = var.primary_redundancy
  immutability_days        = var.immutability_days
  immutability_state       = var.immutability_state
  enable_private_endpoints = var.enable_private_endpoints
  grant_break_glass_owner  = var.grant_break_glass_owner
  monthly_budget_cad       = var.monthly_budget_cad

  tags = {
    project     = "skytech-ep01"
    environment = var.env
    owner       = "sky-technologies"
    managed_by  = "terraform"
  }
}

output "resource_group" { value = module.storage.resource_group }
output "primary_account" { value = module.storage.primary_account }
output "replica_account" { value = module.storage.replica_account }
output "container" { value = module.storage.container }

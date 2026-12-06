terraform {
  required_version = ">= 1.5"
  required_providers {
    aws    = { source = "hashicorp/aws", version = ">= 5.40, < 7.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

variable "env" { type = string }
variable "alert_email" { type = string }
variable "object_lock_mode" { type = string }
variable "object_lock_days" { type = number }
variable "force_destroy" { type = bool }
variable "monthly_budget_usd" { type = number }

locals {
  project = "skytech-ep01"
  tags = {
    project     = local.project
    environment = var.env
    owner       = "sky-technologies"
    managed_by  = "terraform"
  }
}

provider "aws" {
  region = "ca-central-1"
  default_tags { tags = local.tags }
}

provider "aws" {
  alias  = "replica"
  region = "ca-west-1"
  default_tags { tags = local.tags }
}

module "storage" {
  source    = "../../modules/aws-storage-replication"
  providers = { aws = aws, aws.replica = aws.replica }

  name_prefix        = "${local.project}-${var.env}"
  project_tag        = local.project
  alert_email        = var.alert_email
  object_lock_mode   = var.object_lock_mode
  object_lock_days   = var.object_lock_days
  force_destroy      = var.force_destroy
  monthly_budget_usd = var.monthly_budget_usd
}

output "primary_bucket" { value = module.storage.primary_bucket }
output "replica_bucket" { value = module.storage.replica_bucket }
output "alerts_topic_arn" { value = module.storage.alerts_topic_arn }

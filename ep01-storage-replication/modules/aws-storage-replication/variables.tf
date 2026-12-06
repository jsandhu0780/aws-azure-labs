variable "name_prefix" {
  description = "Prefix for all resource names, e.g. skytech-ep01-dev"
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.name_prefix))
    error_message = "Use 3-30 lowercase letters, digits or hyphens."
  }
}

variable "alert_email" {
  description = "Email that receives replication alarms and budget alerts (must confirm the SNS subscription)"
  type        = string
}

variable "object_lock_mode" {
  description = "GOVERNANCE (admins with special permission can bypass) or COMPLIANCE (nobody can delete, not even root)"
  type        = string
  default     = "GOVERNANCE"
  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.object_lock_mode)
    error_message = "Must be GOVERNANCE or COMPLIANCE."
  }
}

variable "object_lock_days" {
  description = "Default retention for every object version written to the replica"
  type        = number
  default     = 30
}

variable "primary_noncurrent_days" {
  description = "How long the primary keeps old versions for quick self-service restore"
  type        = number
  default     = 30
}

variable "replica_glacier_days" {
  description = "Move old replica versions to Glacier Flexible Retrieval after N days"
  type        = number
  default     = 30
}

variable "replica_expire_days" {
  description = "Permanently delete old replica versions after N days (must exceed object_lock_days)"
  type        = number
  default     = 365
}

variable "replication_latency_alarm_seconds" {
  description = "Alarm if any object takes longer than this to replicate (RTC target is 900s)"
  type        = number
  default     = 900
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget for resources tagged with this project"
  type        = number
  default     = 10
}

variable "project_tag" {
  description = "Value of the 'project' cost-allocation tag used by the budget filter"
  type        = string
}

variable "force_destroy" {
  description = "Allow terraform destroy to empty buckets. true for demo/dev, false for prod."
  type        = bool
  default     = false
}

variable "kms_deletion_window_days" {
  type    = number
  default = 30
}

# Audit logs, alerts and budget.

resource "azurerm_monitor_diagnostic_setting" "blob" {
  for_each                   = local.accounts
  name                       = "blob-audit"
  target_resource_id         = "${azurerm_storage_account.this[each.key].id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
  metric { category = "Transaction" }
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                       = "kv-audit"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  enabled_log { category = "AuditEvent" }
  metric { category = "AllMetrics" }
}

resource "azurerm_monitor_action_group" "email" {
  name                = "ag-${var.name_prefix}"
  resource_group_name = azurerm_resource_group.this.name
  short_name          = "skyalerts"
  tags                = var.tags

  email_receiver {
    name                    = "owner"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

# Storage unavailable or erroring.
resource "azurerm_monitor_metric_alert" "availability" {
  for_each            = local.accounts
  name                = "${azurerm_storage_account.this[each.key].name}-availability"
  resource_group_name = azurerm_resource_group.this.name
  scopes              = [azurerm_storage_account.this[each.key].id]
  description         = "Blob availability dropped below 99%. See docs/RUNBOOK.md."
  severity            = 1
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "Availability"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 99
  }

  action { action_group_id = azurerm_monitor_action_group.email.id }
}

# Someone tampering: deleting the account, the replication policy or the key vault.
locals {
  tamper_operations = {
    storage-delete     = "Microsoft.Storage/storageAccounts/delete"
    replication-delete = "Microsoft.Storage/storageAccounts/objectReplicationPolicies/delete"
    keyvault-delete    = "Microsoft.KeyVault/vaults/delete"
  }
}

resource "azurerm_monitor_activity_log_alert" "tamper" {
  for_each            = local.tamper_operations
  name                = "${var.name_prefix}-tamper-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = "global"
  scopes              = [azurerm_resource_group.this.id]
  description         = "Delete operation on protected storage resources. See docs/RUNBOOK.md."
  tags                = var.tags

  criteria {
    category       = "Administrative"
    operation_name = each.value
  }

  action { action_group_id = azurerm_monitor_action_group.email.id }
}

resource "azurerm_consumption_budget_resource_group" "monthly" {
  name              = "budget-${var.name_prefix}"
  resource_group_id = azurerm_resource_group.this.id
  amount            = var.monthly_budget_cad
  time_grain        = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-'01T00:00:00Z'", time_static.created.rfc3339)
  }

  notification {
    enabled        = true
    operator       = "GreaterThan"
    threshold      = 80
    threshold_type = "Forecasted"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    operator       = "GreaterThan"
    threshold      = 100
    contact_emails = [var.alert_email]
  }

  lifecycle { ignore_changes = [time_period] }
}

resource "time_static" "created" {}

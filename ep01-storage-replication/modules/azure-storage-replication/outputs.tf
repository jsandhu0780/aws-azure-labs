output "resource_group" { value = azurerm_resource_group.this.name }
output "primary_account" { value = azurerm_storage_account.this["primary"].name }
output "replica_account" { value = azurerm_storage_account.this["replica"].name }
output "container" { value = azurerm_storage_container.data["primary"].name }
output "key_vault_name" { value = azurerm_key_vault.this.name }
output "log_analytics_workspace_id" { value = azurerm_log_analytics_workspace.this.id }
output "replication_policy_id" { value = azurerm_storage_object_replication.this.source_object_replication_id }

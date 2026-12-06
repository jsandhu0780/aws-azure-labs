data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  s = random_string.suffix.result
  accounts = {
    primary = { location = var.primary_location, redundancy = var.primary_redundancy, letter = "p" }
    replica = { location = var.replica_location, redundancy = var.replica_redundancy, letter = "r" }
  }
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.name_prefix}"
  location = var.primary_location
  tags     = var.tags
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name_prefix}-${local.s}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = var.tags
}

# ---------------- Customer-managed key ----------------
resource "azurerm_user_assigned_identity" "storage" {
  name                = "id-${var.name_prefix}-storage"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = var.tags
}

resource "azurerm_key_vault" "this" {
  name                       = "kv${var.name_prefix}${local.s}"
  resource_group_name        = azurerm_resource_group.this.name
  location                   = azurerm_resource_group.this.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  enable_rbac_authorization  = true
  purge_protection_enabled   = true # required for storage CMK
  soft_delete_retention_days = 7
  tags                       = var.tags

  network_acls {
    default_action = var.network_default_action
    bypass         = "AzureServices"
    ip_rules       = var.allowed_ips
  }
}

resource "azurerm_role_assignment" "kv_admin" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_role_assignment" "kv_storage" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.storage.principal_id
}

# RBAC takes a minute to propagate before the key can be created/used.
resource "time_sleep" "rbac" {
  depends_on      = [azurerm_role_assignment.kv_admin, azurerm_role_assignment.kv_storage]
  create_duration = "90s"
}

resource "azurerm_key_vault_key" "storage" {
  name         = "storage-cmk"
  key_vault_id = azurerm_key_vault.this.id
  key_type     = "RSA"
  key_size     = 3072
  key_opts     = ["wrapKey", "unwrapKey"]
  depends_on   = [time_sleep.rbac]

  rotation_policy {
    automatic { time_before_expiry = "P30D" }
    expire_after         = "P1Y"
    notify_before_expiry = "P29D"
  }
}

# ---------------- Storage accounts ----------------
resource "azurerm_storage_account" "this" {
  for_each = local.accounts

  name                     = "${var.name_prefix}${each.value.letter}${local.s}"
  resource_group_name      = azurerm_resource_group.this.name
  location                 = each.value.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = each.value.redundancy
  access_tier              = "Hot"
  tags                     = var.tags

  # Identity & access: Entra ID only, no keys, no anonymous access.
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  allow_nested_items_to_be_public   = false
  local_user_enabled                = false
  cross_tenant_replication_enabled  = false
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  infrastructure_encryption_enabled = true # double encryption at rest
  public_network_access_enabled     = true # firewall below restricts it; private endpoints optional

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.storage.id]
  }

  customer_managed_key {
    key_vault_key_id          = azurerm_key_vault_key.storage.versionless_id # follows rotation
    user_assigned_identity_id = azurerm_user_assigned_identity.storage.id
  }

  network_rules {
    default_action = var.network_default_action
    bypass         = ["AzureServices", "Logging", "Metrics"]
    ip_rules       = var.allowed_ips
  }

  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = each.key == "primary" # required on the replication source
    delete_retention_policy { days = var.soft_delete_days }
    container_delete_retention_policy { days = var.soft_delete_days }
  }

  # Version-level WORM on the replica only: nobody can delete or overwrite a
  # replicated version until retention expires.
  dynamic "immutability_policy" {
    for_each = each.key == "replica" && var.immutability_state != "Disabled" ? [1] : []
    content {
      allow_protected_append_writes = false
      state                         = var.immutability_state
      period_since_creation_in_days = var.immutability_days
    }
  }

  depends_on = [time_sleep.rbac]
}

resource "azurerm_storage_container" "data" {
  for_each              = local.accounts
  name                  = "data"
  storage_account_id    = azurerm_storage_account.this[each.key].id
  container_access_type = "private"
}

# ---------------- Object replication ----------------
# Deletes on the primary are never replicated, so the replica survives them.
resource "azurerm_storage_object_replication" "this" {
  source_storage_account_id      = azurerm_storage_account.this["primary"].id
  destination_storage_account_id = azurerm_storage_account.this["replica"].id

  rules {
    source_container_name      = azurerm_storage_container.data["primary"].name
    destination_container_name = azurerm_storage_container.data["replica"].name
    copy_blobs_created_after   = "Everything"
  }
}

# ---------------- Lifecycle ----------------
resource "azurerm_storage_management_policy" "replica" {
  storage_account_id = azurerm_storage_account.this["replica"].id

  rule {
    name    = "old-versions-to-archive"
    enabled = true
    filters { blob_types = ["blockBlob"] }
    actions {
      version {
        change_tier_to_archive_after_days_since_creation = var.archive_after_days
        delete_after_days_since_creation                 = var.delete_versions_after_days
      }
    }
  }
}

resource "azurerm_storage_management_policy" "primary" {
  storage_account_id = azurerm_storage_account.this["primary"].id

  rule {
    name    = "expire-old-versions"
    enabled = true
    filters { blob_types = ["blockBlob"] }
    actions {
      version { delete_after_days_since_creation = 30 }
    }
  }
}

# ---------------- Access for the operator (demo/scripts) ----------------
resource "azurerm_role_assignment" "blob_operator" {
  for_each             = local.accounts
  scope                = azurerm_storage_account.this[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Dev only: lets the operator remove UNLOCKED per-version WORM policies so the
# demo can be torn down. Never enable in prod (and Locked policies can't be removed at all).
resource "azurerm_role_assignment" "break_glass" {
  count                = var.grant_break_glass_owner ? 1 : 0
  scope                = azurerm_storage_account.this["replica"].id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = data.azurerm_client_config.current.object_id
}

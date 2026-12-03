# Step 1: foundation — resource group, data lake storage, and Key Vault.
# Azure SQL and Data Factory come in the next steps.

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name   = "${var.project}-${random_string.suffix.result}"
  # Storage account and Key Vault names allow no hyphens and have length limits.
  short  = "${var.project}${random_string.suffix.result}"

  # The identity that gets admin access to Key Vault, storage and SQL.
  # Terraform's own lookup can return the wrong ID for personal Microsoft
  # accounts (e.g. Hotmail), so it can be set explicitly in terraform.tfvars.
  deployer_object_id = coalesce(var.deployer_object_id, data.azurerm_client_config.current.object_id)
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = var.tags
}

# Data lake: raw CSV drops land here for Data Factory to pick up.
resource "azurerm_storage_account" "lake" {
  name                            = "st${local.short}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  is_hns_enabled                  = true # ADLS Gen2
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = true # needed for Terraform to manage containers; tighten later with RBAC-only access
  tags                            = var.tags
}

resource "azurerm_storage_container" "raw" {
  name                  = "raw"
  storage_account_id    = azurerm_storage_account.lake.id
  container_access_type = "private"
}

# Key Vault holds the SQL admin password and connection details (next step).
resource "azurerm_key_vault" "main" {
  name                       = "kv-${local.short}"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = azurerm_resource_group.main.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false # lab only; turn on in production
  tags                       = var.tags
}

# Let whoever runs Terraform manage secrets in the vault.
resource "azurerm_role_assignment" "deployer_kv_admin" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.deployer_object_id
}

# Let whoever runs Terraform upload the generated CSVs with their own sign-in.
resource "azurerm_role_assignment" "deployer_blob_contributor" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.deployer_object_id
}

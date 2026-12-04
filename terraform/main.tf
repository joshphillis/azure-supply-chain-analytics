# Foundation: resource group, data lake storage, Key Vault, and the role
# assignments for the people and identities that use them.
# Azure SQL is in sql.tf; Data Factory is in data_factory.tf.

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name = "${var.project}-${random_string.suffix.result}"
  # Storage account and Key Vault names allow no hyphens and have length limits.
  short = "${var.project}${random_string.suffix.result}"

  # Two identities can be involved:
  #   terraform_object_id - whatever Terraform signs in as (a service principal
  #                         if ARM_CLIENT_ID is set, otherwise your az login)
  #   deployer_object_id  - the person who administers the stack (you)
  # They're the same when Terraform runs under your own az login.
  terraform_object_id = data.azurerm_client_config.current.object_id
  deployer_object_id  = coalesce(var.deployer_object_id, local.terraform_object_id)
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

# Let the deployer read and manage secrets in the vault.
resource "azurerm_role_assignment" "deployer_kv_admin" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.deployer_object_id
}

# If Terraform runs as a different identity (e.g. a service principal), it also
# needs to manage the secrets it creates.
resource "azurerm_role_assignment" "terraform_kv_admin" {
  count                = local.terraform_object_id == local.deployer_object_id ? 0 : 1
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.terraform_object_id
}

# Let the deployer upload the generated CSVs with their own sign-in.
resource "azurerm_role_assignment" "deployer_blob_contributor" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.deployer_object_id
}

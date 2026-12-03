output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "storage_account_name" {
  value = azurerm_storage_account.lake.name
}

output "raw_container_name" {
  value = azurerm_storage_container.raw.name
}

output "key_vault_name" {
  value = azurerm_key_vault.main.name
}

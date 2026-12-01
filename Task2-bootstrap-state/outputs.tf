output "storage_account" {
  description = "State storage account name."
  value       = azurerm_storage_account.state.name
}

output "container" {
  description = "State blob container name."
  value       = azurerm_storage_container.state.name
}

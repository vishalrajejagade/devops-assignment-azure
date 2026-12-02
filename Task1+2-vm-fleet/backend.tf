# Task 2: remote state in an Azure Storage blob container.
# Locking is built in: the azurerm backend takes a blob lease on the state
# file for every write operation, so no separate lock table is needed.
# The storage account and container are created once by ../bootstrap-state.
# Backend blocks cannot read variables, so the values are literal here.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "stvishaljtfstate01"
    container_name       = "tfstate"
    key                  = "vm-fleet/terraform.tfstate"
    use_azuread_auth     = true
  }
}

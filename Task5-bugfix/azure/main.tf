# FIXED Azure equivalent of the Task 5 snippet. See NOTES.md, Task 5.

variable "shared_container_scope" {
  description = "Resource ID of the single blob container roleC may use."
  type        = string
  default     = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-shared-data/providers/Microsoft.Storage/storageAccounts/stacmeshared111/blobServices/default/containers/shared-data"
}

# Fix 1: roleB is a managed identity (a service principal), not a user.
data "azurerm_user_assigned_identity" "role_b" {
  provider = azurerm.sub_a

  name                = "roleB"
  resource_group_name = "rg-identity"
}

# Fix 2: scope the assignment to the one container, not the whole subscription.
resource "azurerm_role_assignment" "role_c" {
  provider = azurerm.sub_b

  scope                = var.shared_container_scope
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = data.azurerm_user_assigned_identity.role_b.principal_id
  principal_type       = "ServicePrincipal"
}

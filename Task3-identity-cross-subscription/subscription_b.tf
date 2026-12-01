# ---------------------------------------------------------------------------
# Subscription B
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "shared" {
  provider = azurerm.sub_b

  name     = "rg-shared-data"
  location = var.location
}

resource "azurerm_storage_account" "shared" {
  provider = azurerm.sub_b

  name                            = var.shared_storage_account_name
  resource_group_name             = azurerm_resource_group.shared.name
  location                        = azurerm_resource_group.shared.location
  account_tier                    = "Standard"
  account_replication_type        = "ZRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
}

# The single named "bucket".
resource "azurerm_storage_container" "shared" {
  provider = azurerm.sub_b

  name                  = var.shared_container_name
  storage_account_id    = azurerm_storage_account.shared.id
  container_access_type = "private"
}

locals {
  shared_container_scope = "${azurerm_storage_account.shared.id}/blobServices/default/containers/${azurerm_storage_container.shared.name}"
}

# roleC: full control of that one container and its blobs, nothing else.
resource "azurerm_role_definition" "role_c" {
  provider = azurerm.sub_b

  name        = "roleC"
  scope       = azurerm_resource_group.shared.id
  description = "Full access to the ${var.shared_container_name} container only."

  permissions {
    actions      = ["Microsoft.Storage/storageAccounts/blobServices/containers/*"]
    data_actions = ["Microsoft.Storage/storageAccounts/blobServices/containers/blobs/*"]
  }

  assignable_scopes = [azurerm_resource_group.shared.id]
}

# The trust-policy equivalent for roleC: assigned to exactly ONE principal,
# roleB's object ID, at the scope of that one container.
resource "azurerm_role_assignment" "role_b_gets_role_c" {
  provider = azurerm.sub_b

  scope              = local.shared_container_scope
  role_definition_id = azurerm_role_definition.role_c.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.role_b.principal_id
  principal_type     = "ServicePrincipal"
}

output "group1_members" {
  description = "Programmatic-only identities (service principal object IDs)."
  value       = { for name, sp in azuread_service_principal.programmatic : name => sp.object_id }
}

output "group2_members" {
  description = "Portal + CLI users."
  value       = [for u in azuread_user.console : u.user_principal_name]
}

output "console_initial_passwords" {
  description = "One-time initial passwords (users must change them at first sign-in)."
  value       = { for name, p in random_password.console : name => p.result }
  sensitive   = true
}

output "role_a_id" {
  description = "roleA role definition ID."
  value       = azurerm_role_definition.role_a.role_definition_resource_id
}

output "role_b_identity" {
  description = "roleB managed identity: resource ID, client ID and principal ID."

  value = {
    id           = azurerm_user_assigned_identity.role_b.id
    client_id    = azurerm_user_assigned_identity.role_b.client_id
    principal_id = azurerm_user_assigned_identity.role_b.principal_id
  }
}

output "role_c_id" {
  description = "roleC role definition ID in subscription B."
  value       = azurerm_role_definition.role_c.role_definition_resource_id
}

output "ci_client_id" {
  description = "Client ID the GitHub workflow uses with azure/login (OIDC, no secret)."
  value       = azuread_application.programmatic["ci"].client_id
}

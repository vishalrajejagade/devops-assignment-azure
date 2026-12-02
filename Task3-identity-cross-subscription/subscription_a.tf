# ---------------------------------------------------------------------------
# Tenant (Entra ID) + Subscription A
# ---------------------------------------------------------------------------

data "azuread_client_config" "current" {}

# --- group1: programmatic only (engine, ci) ----------------------------------
# Programmatic callers are service principals (workload identities). A service
# principal cannot sign in to the Azure portal, so group1 is CLI/API-only by design.

resource "azuread_application" "programmatic" {
  for_each = toset(var.programmatic_identities)

  display_name = each.key
  owners       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "programmatic" {
  for_each = azuread_application.programmatic

  client_id = each.value.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

# ci authenticates with GitHub OIDC federation: short-lived tokens, no secret.
resource "azuread_application_federated_identity_credential" "ci_github" {
  application_id = azuread_application.programmatic["ci"].id
  display_name   = "github-actions"
  description    = "GitHub Actions OIDC for ${var.ci_github_subject}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = var.ci_github_subject
}

resource "azuread_group" "group1" {
  display_name     = "group1"
  description      = "Programmatic (CLI/API) access only: workload identities."
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
  members          = [for sp in azuread_service_principal.programmatic : sp.object_id]
}

# --- group2: full portal + CLI access (two named users) ----------------------

resource "random_password" "console" {
  for_each = toset(var.console_users)

  length      = 24
  special     = true
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
  min_special = 2
}

resource "azuread_user" "console" {
  for_each = toset(var.console_users)

  user_principal_name   = "${each.key}@${var.user_domain}"
  display_name          = each.key
  password              = random_password.console[each.key].result
  force_password_change = true
}

resource "azuread_group" "group2" {
  display_name     = "group2"
  description      = "Portal + CLI access; works through roleA."
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
  members          = [for u in azuread_user.console : u.object_id]
}

# --- roleA: administrative access to everything except IAM -------------------
# In Azure, "IAM" is Microsoft.Authorization (role assignments, role definitions,
# policy, locks). roleA can read them but never write or delete them.

resource "azurerm_role_definition" "role_a" {
  provider = azurerm.sub_a

  name        = "roleA"
  scope       = "/subscriptions/${var.subscription_a_id}"
  description = "Administrative access to all services except identity and access management."

  permissions {
    actions = ["*"]

    not_actions = [
      "Microsoft.Authorization/*/Write",
      "Microsoft.Authorization/*/Delete",
      "Microsoft.Authorization/elevateAccess/Action",
    ]
  }

  assignable_scopes = ["/subscriptions/${var.subscription_a_id}"]
}

resource "azurerm_role_assignment" "group2_role_a" {
  provider = azurerm.sub_a

  scope              = "/subscriptions/${var.subscription_a_id}"
  role_definition_id = azurerm_role_definition.role_a.role_definition_resource_id
  principal_id       = azuread_group.group2.object_id
  principal_type     = "Group"
}

# --- roleB: an identity whose ONLY permission is roleC in subscription B -----
# Azure has no sts:AssumeRole. The equivalent of an assumable role is a
# user-assigned managed identity: a workload "becomes" roleB when roleB is
# attached to its VM / container / function. roleB has no role assignments in
# subscription A at all; its single assignment is roleC in subscription B.

resource "azurerm_resource_group" "identity" {
  provider = azurerm.sub_a

  name     = "rg-identity"
  location = var.location
}

resource "azurerm_user_assigned_identity" "role_b" {
  provider = azurerm.sub_a

  name                = "roleB"
  resource_group_name = azurerm_resource_group.identity.name
  location            = azurerm_resource_group.identity.location
}

# The trust-policy equivalent for roleB: only the engine identity may attach
# (use) roleB, via Managed Identity Operator scoped to roleB alone.
resource "azurerm_role_assignment" "engine_uses_role_b" {
  provider = azurerm.sub_a

  scope                = azurerm_user_assigned_identity.role_b.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azuread_service_principal.programmatic["engine"].object_id
  principal_type       = "ServicePrincipal"
}

# --- Task 4: least-privilege custom roles for the ci identity ----------------

locals {
  app_rg_id = "/subscriptions/${var.subscription_a_id}/resourceGroups/${var.ci_app_resource_group}"

  ci_template_vars = {
    subscription_id    = var.subscription_a_id
    app_resource_group = var.ci_app_resource_group
  }

  ci_roles = {
    for f in ["ci-acr-push", "ci-containerapp-deploy", "ci-artifacts-read"] :
    f => jsondecode(templatefile("${path.module}/../Task4-policies/${f}.json.tftpl", local.ci_template_vars))
  }

  # Each role is assigned only on the exact resource it is meant for.
  ci_assignments = {
    acr_push = {
      role  = "ci-acr-push"
      scope = "${local.app_rg_id}/providers/Microsoft.ContainerRegistry/registries/${var.ci_acr_name}"
    }
    containerapp = {
      role  = "ci-containerapp-deploy"
      scope = "${local.app_rg_id}/providers/Microsoft.App/containerApps/${var.ci_container_app}"
    }
    containerapp_env = {
      role  = "ci-containerapp-deploy"
      scope = "${local.app_rg_id}/providers/Microsoft.App/managedEnvironments/${var.ci_container_app_environment}"
    }
    artifacts = {
      role  = "ci-artifacts-read"
      scope = "${local.app_rg_id}/providers/Microsoft.Storage/storageAccounts/${var.ci_artifacts_storage_account}/blobServices/default/containers/${var.ci_artifacts_container}"
    }
  }
}

resource "azurerm_role_definition" "ci" {
  provider = azurerm.sub_a
  for_each = local.ci_roles

  name        = each.value.Name
  scope       = each.value.AssignableScopes[0]
  description = each.value.Description

  permissions {
    actions          = each.value.Actions
    not_actions      = each.value.NotActions
    data_actions     = each.value.DataActions
    not_data_actions = each.value.NotDataActions
  }

  assignable_scopes = each.value.AssignableScopes
}

resource "azurerm_role_assignment" "ci" {
  provider = azurerm.sub_a
  for_each = local.ci_assignments

  scope              = each.value.scope
  role_definition_id = azurerm_role_definition.ci[each.value.role].role_definition_resource_id
  principal_id       = azuread_service_principal.programmatic["ci"].object_id
  principal_type     = "ServicePrincipal"
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# "Account A": subscription A - groups' access, roleA, roleB, CI permissions.
provider "azurerm" {
  alias           = "sub_a"
  subscription_id = var.subscription_a_id

  features {}
}

# "Account B": subscription B - the shared storage container and roleC.
provider "azurerm" {
  alias               = "sub_b"
  subscription_id     = var.subscription_b_id
  storage_use_azuread = true

  features {}
}

# Users, groups and workload identities live in Microsoft Entra ID (the tenant).
provider "azuread" {
  tenant_id = var.tenant_id
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# roleB lives in subscription A.
provider "azurerm" {
  alias           = "sub_a"
  subscription_id = "00000000-0000-0000-0000-000000000000"

  features {}
}

# The role assignment (roleC) is made in subscription B.
provider "azurerm" {
  alias           = "sub_b"
  subscription_id = "11111111-1111-1111-1111-111111111111"

  features {}
}

variable "subscription_id" {
  description = "Subscription that holds the Terraform state."
  type        = string
  default     = "00000000-0000-0000-0000-000000000000"
}

variable "location" {
  description = "Region for the state storage account."
  type        = string
  default     = "eastus"
}

variable "resource_group_name" {
  description = "Resource group for the state storage. Must match backend.tf."
  type        = string
  default     = "rg-tfstate"
}

variable "storage_account_name" {
  description = "Globally unique storage account for state. Must match backend.tf."
  type        = string
  default     = "stvishaljtfstate01"
}

variable "container_name" {
  description = "Blob container for state files. Must match backend.tf."
  type        = string
  default     = "tfstate"
}

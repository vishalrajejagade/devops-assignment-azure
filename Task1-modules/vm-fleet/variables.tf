variable "instances" {
  description = "Map of VM name => settings. Every VM in the fleet is created from one entry of this single variable."

  type = map(object({
    vm_size              = string
    os_disk_type         = string
    os_disk_size_gb      = number
    key_name             = string
    ssh_public_key       = string
    zone                 = optional(string)
    data_disk_type       = optional(string)
    data_disk_size_gb    = optional(number)
    data_disk_iops       = optional(number)
    data_disk_mbps       = optional(number)
    source_image_version = optional(string, "latest")
  }))

  validation {
    condition = alltrue([
      for name, cfg in var.instances : contains(["Standard_LRS", "StandardSSD_LRS", "StandardSSD_ZRS", "Premium_LRS", "Premium_ZRS"], cfg.os_disk_type)
    ])
    error_message = "os_disk_type must be Standard_LRS, StandardSSD_LRS, StandardSSD_ZRS, Premium_LRS or Premium_ZRS (the types Azure allows for an OS disk)."
  }

  validation {
    condition = alltrue([
      for name, cfg in var.instances : cfg.data_disk_type == null ? true : contains(["Standard_LRS", "StandardSSD_LRS", "Premium_LRS", "PremiumV2_LRS", "UltraSSD_LRS"], cfg.data_disk_type)
    ])
    error_message = "data_disk_type must be Standard_LRS, StandardSSD_LRS, Premium_LRS, PremiumV2_LRS or UltraSSD_LRS."
  }

  validation {
    condition = alltrue([
      for name, cfg in var.instances : !contains(["PremiumV2_LRS", "UltraSSD_LRS"], coalesce(cfg.data_disk_type, "none")) ? true : (cfg.zone != null && cfg.data_disk_size_gb != null && cfg.data_disk_iops != null && cfg.data_disk_mbps != null)
    ])
    error_message = "A PremiumV2_LRS or UltraSSD_LRS data disk needs zone, data_disk_size_gb, data_disk_iops and data_disk_mbps."
  }

  validation {
    condition = alltrue([
      for name, cfg in var.instances : cfg.os_disk_size_gb >= 30
    ])
    error_message = "os_disk_size_gb must be at least 30 GiB (the Ubuntu image size)."
  }
}

variable "protected_instance" {
  description = "Name (key in var.instances) of the VM that gets lifecycle.prevent_destroy and an Azure CanNotDelete lock. null protects none."
  type        = string
  default     = null
}

variable "resource_group_name" {
  description = "Resource group the fleet is deployed into."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "subnet_id" {
  description = "Subnet for every VM's network interface."
  type        = string
}

variable "admin_username" {
  description = "Linux admin user name (SSH key login only)."
  type        = string
  default     = "azureuser"
}

variable "environment" {
  description = "Value of the Environment tag."
  type        = string
}

variable "owner" {
  description = "Value of the Owner tag."
  type        = string
}

variable "tags" {
  description = "Extra tags merged onto every resource. Name, Environment and Owner always win."
  type        = map(string)
  default     = {}
}

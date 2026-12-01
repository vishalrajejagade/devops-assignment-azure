variable "subscription_id" {
  description = "Subscription the fleet is deployed into (Account A)."
  type        = string
  default     = "00000000-0000-0000-0000-000000000000"
}

variable "location" {
  description = "Azure region (must support availability zones and Premium SSD v2)."
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment tag value."
  type        = string
}

variable "owner" {
  description = "Owner tag value."
  type        = string
}

variable "protected_instance" {
  description = "VM that must never be destroyed by Terraform."
  type        = string
}

variable "address_space" {
  description = "Address space of the fleet VNet."
  type        = string
  default     = "10.20.0.0/16"
}

variable "instances" {
  description = "The five VMs, keyed by name. ssh_public_key_path points at each VM's own public key."

  type = map(object({
    vm_size             = string
    os_disk_type        = string
    os_disk_size_gb     = number
    key_name            = string
    ssh_public_key_path = string
    zone                = optional(string)
    data_disk_type      = optional(string)
    data_disk_size_gb   = optional(number)
    data_disk_iops      = optional(number)
    data_disk_mbps      = optional(number)
  }))

  validation {
    condition     = length(var.instances) == 5
    error_message = "Exactly 5 VMs are required."
  }

  validation {
    condition     = length(distinct([for cfg in values(var.instances) : cfg.vm_size])) == length(var.instances)
    error_message = "Every VM must use a different vm_size."
  }

  validation {
    condition     = length(distinct([for cfg in values(var.instances) : cfg.os_disk_type])) == length(var.instances)
    error_message = "Every VM must use a different os_disk_type."
  }

  validation {
    condition     = length(distinct([for cfg in values(var.instances) : cfg.os_disk_size_gb])) == length(var.instances)
    error_message = "Every VM must use a different os_disk_size_gb."
  }

  validation {
    condition     = length(distinct([for cfg in values(var.instances) : cfg.key_name])) == length(var.instances)
    error_message = "Every VM must use a different SSH key."
  }

  validation {
    condition     = anytrue([for cfg in values(var.instances) : contains(["PremiumV2_LRS", "UltraSSD_LRS"], coalesce(cfg.data_disk_type, "none"))])
    error_message = "At least one VM must use provisioned-IOPS storage (PremiumV2_LRS or UltraSSD_LRS, Azure's io1/io2 equivalent)."
  }
}

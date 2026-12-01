locals {
  # Terraform does not allow variables inside a lifecycle block, so the one
  # protected VM (and its data disk) live in their own resources with
  # prevent_destroy = true. Everything is still driven by var.instances.
  protected_instances   = { for name, cfg in var.instances : name => cfg if name == var.protected_instance }
  unprotected_instances = { for name, cfg in var.instances : name => cfg if name != var.protected_instance }

  protected_data_disks   = { for name, cfg in local.protected_instances : name => cfg if cfg.data_disk_type != null }
  unprotected_data_disks = { for name, cfg in local.unprotected_instances : name => cfg if cfg.data_disk_type != null }

  # Only these disk types accept provisioned IOPS / throughput.
  provisioned_types = ["PremiumV2_LRS", "UltraSSD_LRS"]

  required_tags = {
    Environment = var.environment
    Owner       = var.owner
  }

  vm_ids = merge(
    { for name, vm in azurerm_linux_virtual_machine.this : name => vm.id },
    { for name, vm in azurerm_linux_virtual_machine.protected : name => vm.id },
  )

  data_disk_ids = merge(
    { for name, d in azurerm_managed_disk.this : name => d.id },
    { for name, d in azurerm_managed_disk.protected : name => d.id },
  )
}

# The Azure "key pair": a named SSH public key resource per VM.
resource "azurerm_ssh_public_key" "this" {
  for_each = var.instances

  name                = each.value.key_name
  resource_group_name = var.resource_group_name
  location            = var.location
  public_key          = each.value.ssh_public_key

  tags = merge(var.tags, local.required_tags, { Name = each.value.key_name })
}

resource "azurerm_network_interface" "this" {
  for_each = var.instances

  name                = "nic-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }

  tags = merge(var.tags, local.required_tags, { Name = "nic-${each.key}" })

  lifecycle {
    precondition {
      condition     = var.protected_instance == null ? true : contains(keys(var.instances), var.protected_instance)
      error_message = "protected_instance must be null or one of the keys of var.instances."
    }
  }
}

resource "azurerm_linux_virtual_machine" "this" {
  for_each = local.unprotected_instances

  name                            = each.key
  resource_group_name             = var.resource_group_name
  location                        = var.location
  size                            = each.value.vm_size
  zone                            = each.value.zone
  admin_username                  = var.admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.this[each.key].id]

  admin_ssh_key {
    username   = var.admin_username
    public_key = azurerm_ssh_public_key.this[each.key].public_key
  }

  os_disk {
    name                 = "osdisk-${each.key}"
    caching              = "ReadWrite"
    storage_account_type = each.value.os_disk_type
    disk_size_gb         = each.value.os_disk_size_gb
  }

  additional_capabilities {
    ultra_ssd_enabled = each.value.data_disk_type == "UltraSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = each.value.source_image_version
  }

  tags = merge(var.tags, local.required_tags, { Name = each.key })
}

resource "azurerm_linux_virtual_machine" "protected" {
  for_each = local.protected_instances

  name                            = each.key
  resource_group_name             = var.resource_group_name
  location                        = var.location
  size                            = each.value.vm_size
  zone                            = each.value.zone
  admin_username                  = var.admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.this[each.key].id]

  admin_ssh_key {
    username   = var.admin_username
    public_key = azurerm_ssh_public_key.this[each.key].public_key
  }

  os_disk {
    name                 = "osdisk-${each.key}"
    caching              = "ReadWrite"
    storage_account_type = each.value.os_disk_type
    disk_size_gb         = each.value.os_disk_size_gb
  }

  additional_capabilities {
    ultra_ssd_enabled = each.value.data_disk_type == "UltraSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = each.value.source_image_version
  }

  tags = merge(var.tags, local.required_tags, { Name = each.key })

  lifecycle {
    prevent_destroy = true
  }
}

# --- data disks (Premium SSD v2 / Ultra = Azure's provisioned-IOPS disks) ----

resource "azurerm_managed_disk" "this" {
  for_each = local.unprotected_data_disks

  name                 = "datadisk-${each.key}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  zone                 = each.value.zone
  storage_account_type = each.value.data_disk_type
  create_option        = "Empty"
  disk_size_gb         = each.value.data_disk_size_gb
  disk_iops_read_write = contains(local.provisioned_types, each.value.data_disk_type) ? each.value.data_disk_iops : null
  disk_mbps_read_write = contains(local.provisioned_types, each.value.data_disk_type) ? each.value.data_disk_mbps : null

  tags = merge(var.tags, local.required_tags, { Name = "datadisk-${each.key}" })
}

resource "azurerm_managed_disk" "protected" {
  for_each = local.protected_data_disks

  name                 = "datadisk-${each.key}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  zone                 = each.value.zone
  storage_account_type = each.value.data_disk_type
  create_option        = "Empty"
  disk_size_gb         = each.value.data_disk_size_gb
  disk_iops_read_write = contains(local.provisioned_types, each.value.data_disk_type) ? each.value.data_disk_iops : null
  disk_mbps_read_write = contains(local.provisioned_types, each.value.data_disk_type) ? each.value.data_disk_mbps : null

  tags = merge(var.tags, local.required_tags, { Name = "datadisk-${each.key}" })

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_virtual_machine_data_disk_attachment" "this" {
  for_each = local.data_disk_ids

  managed_disk_id    = each.value
  virtual_machine_id = local.vm_ids[each.key]
  lun                = 0
  caching            = contains(local.provisioned_types, var.instances[each.key].data_disk_type) ? "None" : "ReadOnly"
}

# Azure-side protection as well as Terraform-side: blocks deletion from the
# portal, CLI or any other tool until the lock is removed.
resource "azurerm_management_lock" "protected_vm" {
  for_each = azurerm_linux_virtual_machine.protected

  name       = "lock-${each.key}"
  scope      = each.value.id
  lock_level = "CanNotDelete"
  notes      = "Protected instance: holds the database. Remove this lock deliberately before any delete."
}

resource "azurerm_management_lock" "protected_disk" {
  for_each = azurerm_managed_disk.protected

  name       = "lock-${each.key}-data"
  scope      = each.value.id
  lock_level = "CanNotDelete"
  notes      = "Database data disk of the protected instance."
}

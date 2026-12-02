locals {
  required_tags = {
    Environment = var.environment
    Owner       = var.owner
  }
}

resource "azurerm_resource_group" "fleet" {
  name     = "rg-vm-fleet-${var.environment}"
  location = var.location

  tags = merge(local.required_tags, { Name = "rg-vm-fleet-${var.environment}" })
}

resource "azurerm_virtual_network" "fleet" {
  name                = "vnet-vm-fleet-${var.environment}"
  resource_group_name = azurerm_resource_group.fleet.name
  location            = azurerm_resource_group.fleet.location
  address_space       = [var.address_space]

  tags = merge(local.required_tags, { Name = "vnet-vm-fleet-${var.environment}" })
}

resource "azurerm_subnet" "vms" {
  name                 = "snet-vms"
  resource_group_name  = azurerm_resource_group.fleet.name
  virtual_network_name = azurerm_virtual_network.fleet.name
  address_prefixes     = [cidrsubnet(var.address_space, 8, 1)]
}

module "vm_fleet" {
  source = "../Task1-modules/vm-fleet"

  resource_group_name = azurerm_resource_group.fleet.name
  location            = azurerm_resource_group.fleet.location
  subnet_id           = azurerm_subnet.vms.id
  protected_instance  = var.protected_instance
  environment         = var.environment
  owner               = var.owner

  instances = {
    for name, cfg in var.instances : name => {
      vm_size           = cfg.vm_size
      os_disk_type      = cfg.os_disk_type
      os_disk_size_gb   = cfg.os_disk_size_gb
      key_name          = cfg.key_name
      ssh_public_key    = file(pathexpand(cfg.ssh_public_key_path))
      zone              = cfg.zone
      data_disk_type    = cfg.data_disk_type
      data_disk_size_gb = cfg.data_disk_size_gb
      data_disk_iops    = cfg.data_disk_iops
      data_disk_mbps    = cfg.data_disk_mbps
    }
  }
}

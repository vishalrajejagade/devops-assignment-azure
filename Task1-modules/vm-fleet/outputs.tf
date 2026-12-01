output "instance_ids" {
  description = "Map of VM name => Azure resource ID."
  value       = local.vm_ids
}

output "private_ips" {
  description = "Map of VM name => private IP."
  value       = { for name, nic in azurerm_network_interface.this : name => nic.private_ip_address }
}

output "protected_instance" {
  description = "VM that carries lifecycle.prevent_destroy and a CanNotDelete lock."
  value       = var.protected_instance
}

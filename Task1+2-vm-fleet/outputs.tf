output "instance_ids" {
  description = "VM name => Azure resource ID."
  value       = module.vm_fleet.instance_ids
}

output "private_ips" {
  description = "VM name => private IP."
  value       = module.vm_fleet.private_ips
}

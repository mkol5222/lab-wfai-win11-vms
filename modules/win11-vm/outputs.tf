output "vm_name" {
  description = "Name of the virtual machine"
  value       = azurerm_windows_virtual_machine.main.name
}

output "public_ip_address" {
  description = "Public IP address of the VM"
  value       = azurerm_public_ip.main.ip_address
}

output "fqdn" {
  description = "DNS hostname (FQDN) of the VM's public IP"
  value       = azurerm_public_ip.main.fqdn
}

output "admin_username" {
  description = "Admin username for RDP connection"
  value       = var.admin_username
}

output "admin_password" {
  description = "Admin password for RDP connection"
  value       = local.admin_password
  sensitive   = true
}

output "rdp_connection" {
  description = "RDP connection command"
  value       = "mstsc /v:${coalesce(azurerm_public_ip.main.fqdn, azurerm_public_ip.main.ip_address)}"
}

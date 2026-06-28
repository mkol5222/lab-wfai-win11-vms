output "vm_name" {
  description = "Name of the Guacamole VM"
  value       = azurerm_linux_virtual_machine.guac.name
}

output "public_ip_address" {
  description = "Public IP address of the Guacamole VM"
  value       = azurerm_public_ip.guac.ip_address
}

output "fqdn" {
  description = "FQDN of the Guacamole VM"
  value       = azurerm_public_ip.guac.fqdn
}

output "private_ip_address" {
  description = "Private IP address of the Guacamole VM"
  value       = azurerm_network_interface.guac.private_ip_address
}

output "dashboard_url" {
  description = "Guacamole dashboard URL"
  value       = "https://${azurerm_public_ip.guac.fqdn}/guacamole/"
}

output "default_credentials" {
  description = "Login credentials"
  value       = "guacadmin / Welcom3Hom3 (or hiro / Welcom3Hom3)"
  sensitive   = true
}

output "vnet_id" {
  description = "Virtual Network ID"
  value       = azurerm_virtual_network.guac.id
}

output "subnet_id" {
  description = "Subnet ID"
  value       = azurerm_subnet.guac.id
}

output "admin_username" {
  description = "Admin username for SSH"
  value       = var.admin_username
}

output "ssh_command" {
  description = "SSH command to connect to the VM"
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.guac.ip_address}"
}

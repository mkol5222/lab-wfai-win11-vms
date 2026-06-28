output "resource_group_name" {
  description = "Name of the resource group"
  value       = azurerm_resource_group.main.name
}

output "vms" {
  description = "Per-VM IP and username (no passwords)"
  value = {
    for name, vm in module.vm : name => {
      public_ip_address = vm.public_ip_address
      hostname          = vm.fqdn
      admin_username    = vm.admin_username
      rdp_connection    = vm.rdp_connection
    }
  }
}

output "vms_json" {
  description = "VM details as JSON for scripting (includes passwords)"
  sensitive   = true
  value       = jsonencode(local.vm_report)
}

# Preformatted table including passwords. Print with: terraform output -raw summary_table
output "summary_table" {
  description = "Plain-text summary table with IP, username and password"
  sensitive   = true
  value = join("\n", concat(
    [
      format("%-22s  %-40s  %-16s  %-14s  %s", "VM", "HOSTNAME", "IP", "USERNAME", "PASSWORD"),
      format("%-22s  %-40s  %-16s  %-14s  %s", "----------------------", "----------------------------------------", "----------------", "--------------", "----------------"),
    ],
    [
      for name, vm in local.vm_report :
      format("%-22s  %-40s  %-16s  %-14s  %s", name, vm.hostname, vm.ip, vm.username, vm.password)
    ],
  ))
}

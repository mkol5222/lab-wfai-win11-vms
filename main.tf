resource "azurerm_resource_group" "main" {
  name     = local.resource_group_name
  location = var.location
}

locals {
  animals = ["cat", "fox", "owl", "wolf", "bear", "hawk", "lynx", "puma", "otter", "seal", "crow", "deer", "dog", "lion", "tiger", "horse", "sheep", "goat", "pig", "cow", "duck", "swan", "eagle", "shark", "whale", "zebra", "mouse", "rabbit", "monkey", "camel", "donkey", "panda"]

  # Deterministic pool of unique names, e.g. win11-dev-cat. Slice to the requested count.
  all_names = [for animal in local.animals : "win11-${var.envname}-${animal}"]
  vm_names  = toset(slice(local.all_names, 0, var.vm_count))
}

module "vm" {
  source   = "./modules/win11-vm"
  for_each = local.vm_names

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  vm_name        = each.key
  vm_size        = var.vm_size
  admin_username = var.admin_username
  admin_password = var.admin_password
  envname        = var.envname
}

# Connection details for every VM. Sensitive because it carries passwords.
locals {
  vm_report = {
    for name, vm in module.vm : name => {
      ip       = vm.public_ip_address
      hostname = coalesce(vm.fqdn, vm.public_ip_address)
      username = vm.admin_username
      password = vm.admin_password
      rdp      = vm.rdp_connection
    }
  }
}

# HTML report generated as part of `terraform apply`.
resource "local_sensitive_file" "report" {
  filename = "${path.module}/vms.html"
  content = templatefile("${path.module}/report.tftpl", {
    resource_group = azurerm_resource_group.main.name
    location       = azurerm_resource_group.main.location
    vms            = local.vm_report
  })
}

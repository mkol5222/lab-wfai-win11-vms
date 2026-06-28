locals {
  # Extract animal from vm_name (format: win11-<envname>-<animal>)
  name_parts = split("-", var.vm_name)
  animal     = length(local.name_parts) >= 3 ? local.name_parts[length(local.name_parts) - 1] : "vm"
}

resource "azurerm_virtual_network" "main" {
  name                = "${var.envname}-${local.animal}-vnet"
  address_space       = [var.address_space]
  location            = var.location
  resource_group_name = var.resource_group_name
}

resource "azurerm_subnet" "main" {
  name                 = "${var.envname}-${local.animal}-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [var.subnet_prefix]
}

resource "azurerm_public_ip" "main" {
  name                = "${var.envname}-${local.animal}-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "${local.animal}-${var.envname}"
}

resource "azurerm_network_security_group" "main" {
  name                = "${var.envname}-${local.animal}-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name

  security_rule {
    name                       = "RDP"
    priority                   = 1000
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "main" {
  name                = "${var.envname}-${local.animal}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.main.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.main.id
  }
}

resource "azurerm_network_interface_security_group_association" "main" {
  network_interface_id      = azurerm_network_interface.main.id
  network_security_group_id = azurerm_network_security_group.main.id
}

# Generate a strong password when the caller doesn't supply one.
resource "random_password" "admin" {
  count = var.admin_password == null ? 1 : 0

  length           = 24
  special          = true
  override_special = "!@#$%^&*()-_=+"
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

locals {
  admin_password = var.admin_password != null ? var.admin_password : random_password.admin[0].result
}

resource "azurerm_windows_virtual_machine" "main" {
  name                = var.vm_name
  computer_name       = "${local.animal}-${var.envname}"
  resource_group_name = var.resource_group_name
  location            = var.location
  size                = var.vm_size
  admin_username      = var.admin_username
  admin_password      = local.admin_password

  network_interface_ids = [
    azurerm_network_interface.main.id,
  ]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 127
  }

  source_image_reference {
    publisher = "MicrosoftWindowsDesktop"
    offer     = "windows-11"
    sku       = "win11-24h2-pro"
    version   = "latest"
  }

  identity {
    type = "SystemAssigned"
  }
}

locals {
  setup_script_b64  = base64encode(file("${path.module}/setup.ps1"))
  addmcps_script_b64 = base64encode(templatefile("${path.module}/addmcps.ps1", {
    management_host = var.management_host
    mgmt_username   = var.mgmt_username
    mgmt_password   = var.mgmt_password
  }))
}

resource "azurerm_virtual_machine_extension" "deploy_setup_script" {
  name                       = "deploy-setup-script"
  virtual_machine_id         = azurerm_windows_virtual_machine.main.id
  publisher                  = "Microsoft.Compute"
  type                       = "CustomScriptExtension"
  type_handler_version       = "1.10"
  auto_upgrade_minor_version = true

  # Drop setup.ps1 and addmcps.ps1 on Public Desktop (visible to all users).
  # Using only Public Desktop avoids creating user profile folders prematurely, which would
  # cause Azure AD users to get suffixed profile paths like "hiro.COMPUTERNAME".
  settings = <<SETTINGS
    {
      "commandToExecute": "powershell -ExecutionPolicy Bypass -Command \"$setup = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('${local.setup_script_b64}')); $addmcps = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('${local.addmcps_script_b64}')); $desk = Join-Path $env:PUBLIC 'Desktop'; [System.IO.File]::WriteAllText((Join-Path $desk 'setup.ps1'), $setup); [System.IO.File]::WriteAllText((Join-Path $desk 'addmcps.ps1'), $addmcps)\""
    }
  SETTINGS

  depends_on = [azurerm_windows_virtual_machine.main]
}

# BGInfo - displays VM info on desktop wallpaper using Run Command
resource "azurerm_virtual_machine_run_command" "bginfo" {
  name               = "deploy-bginfo"
  location           = var.location
  virtual_machine_id = azurerm_windows_virtual_machine.main.id

  source {
    script = templatefile("${path.module}/bginfo.ps1", {
      animal  = local.animal
      vm_name = var.vm_name
    })
  }

  depends_on = [azurerm_virtual_machine_extension.deploy_setup_script]
}

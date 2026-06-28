locals {
  resource_group_name = "rg-guacamole-${var.environment_name}"
  admin_ssh_key       = var.admin_ssh_key != "" ? var.admin_ssh_key : file(pathexpand("~/.ssh/id_rsa.pub"))
  # FQDN can be computed before public IP exists since we control the domain_name_label
  guacamole_fqdn      = "guacamole-${var.environment_name}.${var.location}.cloudapp.azure.com"
}

resource "azurerm_resource_group" "guac" {
  name     = local.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_virtual_network" "guac" {
  name                = "vnet-${var.environment_name}"
  address_space       = [var.vnet_address_space]
  location            = azurerm_resource_group.guac.location
  resource_group_name = azurerm_resource_group.guac.name

  tags = var.tags
}

# Create subnet
resource "azurerm_subnet" "guac" {
  name                 = "subnet-${var.environment_name}"
  resource_group_name  = azurerm_resource_group.guac.name
  virtual_network_name = azurerm_virtual_network.guac.name
  address_prefixes     = [var.subnet_address_prefix]
}

# Create public IP
resource "azurerm_public_ip" "guac" {
  name                = "pip-${var.environment_name}"
  location            = azurerm_resource_group.guac.location
  resource_group_name = azurerm_resource_group.guac.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "guacamole-${var.environment_name}"

  tags = var.tags
}

# Create network interface
resource "azurerm_network_interface" "guac" {
  name                = "nic-${var.environment_name}"
  location            = azurerm_resource_group.guac.location
  resource_group_name = azurerm_resource_group.guac.name

  ip_configuration {
    name                          = "testconfiguration1"
    subnet_id                     = azurerm_subnet.guac.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.guac.id
  }

  tags = var.tags
}

# Create Network Security Group
resource "azurerm_network_security_group" "guac" {
  name                = "nsg-${var.environment_name}"
  location            = azurerm_resource_group.guac.location
  resource_group_name = azurerm_resource_group.guac.name

  security_rule {
    name                       = "SSH"
    priority                   = 1000
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "HTTP"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "HTTPS"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = var.tags
}

# Associate NSG with subnet
resource "azurerm_subnet_network_security_group_association" "guac" {
  subnet_id                 = azurerm_subnet.guac.id
  network_security_group_id = azurerm_network_security_group.guac.id
}

# Create Linux VM with cloud-init setup
resource "azurerm_linux_virtual_machine" "guac" {
  name                = "vm-${var.environment_name}"
  location            = azurerm_resource_group.guac.location
  resource_group_name = azurerm_resource_group.guac.name
  size                = var.vm_size

  admin_username = var.admin_username

  admin_ssh_key {
    username   = var.admin_username
    public_key = local.admin_ssh_key
  }

  network_interface_ids = [
    azurerm_network_interface.guac.id,
  ]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # Run setup.sh automatically on first boot via cloud-init
  custom_data = base64encode(templatefile("${path.module}/setup.sh", {
    domain_name = local.guacamole_fqdn
  }))

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

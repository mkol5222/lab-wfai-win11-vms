variable "resource_group_name" {
  description = "Name of the resource group to create resources in"
  type        = string
}

variable "location" {
  description = "Azure region for resources"
  type        = string
}

variable "vm_name" {
  description = "Name of the virtual machine"
  type        = string
}

variable "envname" {
  description = "Environment name to be used in resource names"
  type        = string
  default     = "dev"
}

variable "vm_size" {
  description = "Size of the virtual machine"
  type        = string
  default     = "Standard_B4as_v2"
}

variable "admin_username" {
  description = "Admin username for the VM"
  type        = string
  default     = "azureuser"
}

variable "admin_password" {
  description = "Admin password for the VM. If null, a strong password is generated."
  type        = string
  sensitive   = true
  default     = null
}

variable "address_space" {
  description = "Address space for the virtual network"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnet_prefix" {
  description = "Address prefix for the subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "management_host" {
  description = "Hostname for quantum management MCP server"
  type        = string
  default     = "cpman.duckdns.org"
}

variable "mgmt_username" {
  description = "Username for quantum management MCP server"
  type        = string
  default     = "admin"
}

variable "mgmt_password" {
  description = "Password for quantum management MCP server"
  type        = string
  sensitive   = true
  default     = "demo123"
}

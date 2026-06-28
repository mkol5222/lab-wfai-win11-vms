variable "envname" {
  description = "Environment name derived from envId (e.g., 'prod', 'dev', 'test'). Used in resource group and VM names."
  type        = string
  default     = "dev"
}

variable "resource_group_name" {
  description = "Name of the resource group shared by all VMs"
  type        = string
  default     = ""
}

locals {
  # Use provided resource_group_name or generate from envname
  effective_resource_group_name = var.resource_group_name != "" ? var.resource_group_name : "rg-win11-${var.envname}"
}

variable "location" {
  description = "Azure region for resources"
  type        = string
  default     = "westeurope"
}

variable "vm_count" {
  description = "Number of VMs to create. They are auto-named win11-<envname>-<animal>."
  type        = number
  default     = 1

  validation {
    condition     = var.vm_count >= 0 && var.vm_count <= 20
    error_message = "vm_count must be between 0 and 20."
  }
}

variable "vm_size" {
  description = "VM size applied to every VM"
  type        = string
  default     = "Standard_B4as_v2"
}

variable "admin_username" {
  description = "Admin username applied to every VM"
  type        = string
  default     = "hiro"
}

variable "admin_password" {
  description = "Admin password applied to every VM. If null, a strong password is generated per VM."
  type        = string
  sensitive   = true
  default     = "Welcom3Hom3!"
}

locals {
  resource_group_name = local.effective_resource_group_name
}

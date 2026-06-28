terraform {
  required_version = ">= 1.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {
    virtual_machine {
      delete_os_disk_on_deletion     = true
      graceful_shutdown              = false
      skip_shutdown_and_force_delete = false
    }

    # Delete the resource group via the Azure API even if it still contains
    # nested resources (e.g. orphaned OS disks). This guarantees `make down`
    # cleans up everything in the RG, including storage, before removing it.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }

  # Uses Azure CLI authentication by default
  # Run 'az login' before terraform apply
}

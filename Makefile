.PHONY: up down init plan sp-login sp-show env-encrypt rdp-up rdp-down rdp-init rdp-sync rdp-list rdp-output winapp winapp-delete

# Inject TF_VAR_* and credentials from .env via dotenvx for every terraform run.
TF := dotenvx run --quiet --

# Support `make up <count>` (0..20): capture the trailing number and turn it
# into a no-op target so make doesn't try to build it as a goal.
ifeq (up,$(firstword $(MAKECMDGOALS)))
  COUNT := $(word 2,$(MAKECMDGOALS))
  ifneq ($(COUNT),)
    $(eval $(COUNT):;@:)
  endif
endif

# Initialize Terraform
init:
	$(TF) terraform init

# Create Win11 VMs. Usage: `make up` (default count) or `make up <count>` (0..20).
# Uses TF_VAR_envId from .env as envname
up: init
	@ENVID=$$(dotenvx get TF_VAR_envId); $(TF) terraform apply -auto-approve -var envname=$$ENVID $(if $(COUNT),-var vm_count=$(COUNT))

# Destroy Win11 VMs
down:
	@ENVID=$$(dotenvx get TF_VAR_envId); $(TF) terraform destroy -auto-approve -var envname=$$ENVID

# Guacamole uses .env from root directory
TF_GUAC := dotenvx run --env-file=../../.env --quiet --

# Initialize Guacamole Terraform (separate state)
rdp-init:
	cd modules/guacamole && $(TF_GUAC) terraform init

# Deploy Guacamole RDP proxy (independent state in modules/guacamole)
# Auto-generates SSH key if not present
rdp-up: rdp-init
	@if [ ! -f ~/.ssh/id_rsa ]; then \
		echo "Generating SSH key pair..."; \
		ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa -N ""; \
	fi
	@ENVID=$$(dotenvx get TF_VAR_envId); \
	cd modules/guacamole && TF_VAR_environment_name=$${TF_VAR_environment_name:-$$ENVID} $(TF_GUAC) terraform apply -auto-approve

# Destroy Guacamole RDP proxy
rdp-down:
	cd modules/guacamole && $(TF_GUAC) terraform destroy -auto-approve

# Sync Win11 VMs to Guacamole as RDP connections (requires jq)
rdp-sync:
	@./scripts/rdp-sync.sh

# List Win11 VMs with Guacamole credentials and links
rdp-list:
	@./scripts/rdplist.sh

# Show Guacamole terraform outputs
rdp-output:
	cd modules/guacamole && $(TF_GUAC) terraform output

# Update macOS Windows App bookmarks for all Win11 VMs
winapp:
	@./scripts/winapp-bookmarks.sh

# Delete all Windows App bookmarks
winapp-delete:
	@./scripts/winapp-delete-all.sh

# Show plan without applying
plan: init
	$(TF) terraform plan

# Authenticate the Azure CLI using the Service Principal stored in .env
sp-login:
	az login --service-principal \
	  -u $$(dotenvx get TF_VAR_appId) \
	  -p $$(dotenvx get TF_VAR_password) \
	  --tenant $$(dotenvx get TF_VAR_tenant)
	az account set --subscription $$(dotenvx get TF_VAR_subscriptionId)
	az account show -o table

# Show the currently active Azure subscription/identity
sp-show:
	az account show -o table

# Encrypt secret values at rest in .env (writes keys to .env.keys, git-ignored)
env-encrypt:
	dotenvx encrypt

# Win11 Terraform Lab Environment

Automated provisioning of Windows 11 VMs on Azure with Guacamole RDP proxy and macOS Windows App integration.

> **Note:** This is an educational lab environment. Default passwords (`Welcom3Hom3`, `Welcom3Hom3!`) are intentionally simple for training purposes. Do not use these defaults in production.

## Prerequisites

- GitHub account with GitHub Codespaces, or local dev container in VS Code
- Azure subscription with permissions to create subscription-level Service Principal (SP)

## Azure Service Principal Setup

1. Open [Azure Cloud Shell](https://shell.azure.com) in Bash
2. (Optional) Review the SP creation script:
   ```shell
   curl -sL https://run.klaud.online/labspx.sh
   ```
3. Create the Service Principal:
   ```shell
   curl -sL https://run.klaud.online/labspx.sh | bash
   ```

## Configuration

### Set Up Environment Variables

Open a terminal in your Codespace/dev container and configure the Service Principal credentials from the Azure shell output:

```shell
touch .env

dotenvx set TF_VAR_subscriptionId "<your-subscription-id>"
dotenvx set TF_VAR_tenant "<your-tenant-id>"
dotenvx set TF_VAR_appId "<your-app-id>"
dotenvx set TF_VAR_password "<your-password>"
dotenvx set TF_VAR_displayName "<your-display-name>"

# Verify variables are set
dotenvx run -- env | grep TF_VAR_

# Authenticate to Azure
make sp-login
```

## Quick Start

```shell
# Deploy 2 Win11 VMs
make up 2

# Deploy Guacamole RDP proxy
make rdp-up

# Sync VMs to Guacamole (creates per-animal users)
make rdp-sync

# Update macOS Windows App bookmarks
make winapp
```

## Win11 VMs

### Create VMs

```shell
# Create 1 VM (can be 0..20)
make up 1

# Create multiple VMs
make up 5
```

This will:
1. Provision VMs named `win11-<envId>-<animal>` (e.g., `win11-19b1c1c5-cat`, `win11-19b1c1c5-fox`)
2. Generate `vms.html` with connection details for all provisioned VMs

### Destroy VMs

```shell
make down
```

### Access VM Connection Details

After provisioning, open `vms.html` in your browser to see:
- Each VM's public IP address
- FQDN (DNS hostname)
- Admin username & password
- RDP connection command

## Guacamole RDP Proxy

Guacamole provides browser-based RDP access to Win11 VMs. It runs as an **independent deployment** with separate Terraform state.

### Deploy Guacamole

```shell
make rdp-up
```

This will:
- Create a Linux VM with Docker
- Deploy Guacamole with PostgreSQL backend
- Configure Caddy for automatic HTTPS (Let's Encrypt)
- Create admin users: `guacadmin` and `hiro`

### Access Guacamole

After deployment (~3-5 minutes), access the dashboard:

```shell
make rdp-output   # Shows dashboard URL
```

Dashboard URL: `https://guacamole-<envId>.<region>.cloudapp.azure.com/guacamole/`

**Login credentials:**
| User | Password | Role |
|------|----------|------|
| `guacadmin` | `Welcom3Hom3` | Admin |
| `hiro` | `Welcom3Hom3` | Admin |

### Sync VMs to Guacamole

Automatically create RDP connections and per-animal users:

```shell
make rdp-sync
```

This will:
- Create an RDP connection for each Win11 VM
- Create a user for each animal (e.g., `cat`, `fox`) with password `Welcom3Hom3`
- Grant each user access **only to their own VM**

**Example:**
| User | Password | Can access |
|------|----------|------------|
| `cat` | `Welcom3Hom3` | `win11-19b1c1c5-cat` only |
| `fox` | `Welcom3Hom3` | `win11-19b1c1c5-fox` only |

### Destroy Guacamole

```shell
make rdp-down
```

## macOS Windows App Integration

Update Windows App bookmarks for all Win11 VMs:

```shell
make winapp
```

This will:
- Delete existing bookmarks with matching names
- Create bookmarks for each VM with saved credentials
- Use deterministic UUIDs (re-running updates same bookmarks)

Bookmarks appear as `<animal>-<envId>` (e.g., `cat-19b1c1c5`).

## VM Management Scripts

### vmlist.sh - List All VMs

```shell
./vmlist.sh
```

Output shows VM Name, Public IP, FQDN, and Private IP.

### vmupload.sh - Upload Files to VMs

```shell
# Upload to all VMs
./vmupload.sh /path/to/file.txt

# Upload to specific VM (pattern matching)
./vmupload.sh /path/to/file.txt cat
```

Files are placed on the Desktop at `C:\Users\Public\Desktop\`

### vmexec.sh - Execute PowerShell Scripts on VMs

```shell
# Execute on all VMs
./vmexec.sh /path/to/script.ps1

# Execute on specific VM
./vmexec.sh /path/to/script.ps1 cat
```

## Make Targets Summary

| Target | Description |
|--------|-------------|
| `make up [N]` | Create N Win11 VMs (default: 1) |
| `make down` | Destroy Win11 VMs |
| `make plan` | Show Terraform plan |
| `make rdp-up` | Deploy Guacamole RDP proxy |
| `make rdp-down` | Destroy Guacamole |
| `make rdp-sync` | Sync VMs to Guacamole with per-animal users |
| `make rdp-output` | Show Guacamole outputs |
| `make rdp-list` | List VMs with Guacamole credentials |
| `make winapp` | Update macOS Windows App bookmarks |
| `make winapp-delete` | Delete all Windows App bookmarks |
| `make sp-login` | Authenticate Azure CLI with Service Principal |
| `make sp-show` | Show current Azure identity |
| `make env-encrypt` | Encrypt .env secrets |

## Project Structure

```
.
├── main.tf                     # Main Win11 infrastructure
├── variables.tf                # Input variables
├── outputs.tf                  # Terraform outputs
├── Makefile                    # Make targets
├── .env                        # Environment variables (git-ignored)
├── vms.html                    # Generated VM connection details
├── modules/
│   ├── win11-vm/               # Win11 VM module
│   └── guacamole/              # Guacamole module (independent state)
│       ├── main.tf
│       ├── setup.sh            # Cloud-init configuration
│       └── terraform.tfstate   # Separate state file
└── scripts/
    ├── rdp-sync.sh             # Sync VMs to Guacamole
    ├── rdplist.sh              # List VMs with Guacamole credentials
    ├── winapp-bookmarks.sh     # macOS Windows App bookmarks
    └── winapp-delete-all.sh    # Delete all Windows App bookmarks
```

## Cleanup

```shell
# Destroy Win11 VMs only
make down

# Destroy Guacamole only
make rdp-down

# Destroy everything
make down && make rdp-down
```

## Appendix: VM Provisioning Details

When a Win11 VM is created, three PowerShell scripts are involved:

### Execution Flow

```
VM Created
    │
    ▼
┌─────────────────────────────────────────┐
│ 1. CustomScriptExtension (automatic)    │
│    └─ Drops setup.ps1 & addmcps.ps1     │
│       to C:\Users\Public\Desktop        │
└─────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────┐
│ 2. VM Run Command (automatic)           │
│    └─ Executes bginfo.ps1               │
│       - Downloads BGInfo from Sysinternals│
│       - Creates VM-INFO-{animal}.txt    │
│       - Displays info on wallpaper      │
└─────────────────────────────────────────┘
```

### Script Summary

| Script | Execution | Purpose |
|--------|-----------|---------|
| `bginfo.ps1` | Automatic (system) | Downloads BGInfo, displays VM name/IP on wallpaper, creates info file |
| `setup.ps1` | Manual (user) | Installs: Claude Desktop, VS Code, Node.js, Chrome, GitHub Copilot |
| `addmcps.ps1` | Manual (user) | Configures MCP servers for Claude Desktop |

### What Happens Automatically

1. **BGInfo installed** - VM info displayed on desktop wallpaper
2. **VM-INFO-{animal}.txt created** on desktop with:
   - VM name, hostname, IPs
   - Login credentials
3. **setup.ps1 & addmcps.ps1** placed on desktop for user to run later

### Manual Steps (Run After First Login)

```powershell
# Install developer tools (Claude, VS Code, Node.js, etc.)
powershell -ExecutionPolicy Bypass -File "$HOME\Desktop\setup.ps1"

# Configure Claude MCP servers
powershell -ExecutionPolicy Bypass -File "$HOME\Desktop\addmcps.ps1"
```

These scripts require user context because winget needs an interactive session.

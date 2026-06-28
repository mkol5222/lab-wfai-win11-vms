# Guacamole RDP Proxy Module

A Terraform module that deploys Apache Guacamole with Caddy reverse proxy and Let's Encrypt HTTPS on Ubuntu LTS.

## Purpose

Provides remote desktop access (RDP) to Windows VMs through a web browser when direct connections are restricted. Acts as a central access point for managing multiple RDP hosts.

## Features

- **Apache Guacamole** - Clientless remote desktop gateway
- **Caddy Reverse Proxy** - Automatic HTTPS with Let's Encrypt
- **Docker Deployment** - PostgreSQL backend for connection persistence
- **Auto HTTPS** - Zero-touch certificate provisioning
- **Cloud-init** - Fully automated setup

## Usage

### Basic Configuration

```hcl
module "guacamole" {
  source = "./modules/guacamole"

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  admin_ssh_key = file("~/.ssh/id_rsa.pub")
  domain_name   = "guac.example.com"  # Must point to the public IP

  tags = {
    Environment = "production"
  }
}
```

### Configure DNS

Point your domain name to the public IP:

```bash
guac.example.com  A  <public_ip_from_output>
```

## Outputs

- `public_ip_address` - Public IP for DNS pointing
- `fqdn` - Auto-generated FQDN
- `dashboard_url` - Direct URL to Guacamole
- `ssh_command` - SSH access command
- `vnet_id` / `subnet_id` - Network IDs for peering with RDP hosts

## Initial Setup

After deployment:

1. Access https://guac.example.com/guacamole/
2. Login with `guacadmin` / `guacadmin`
3. Go to **Settings > Connections** to add RDP hosts
4. For each Windows VM, create a connection with:
   - Protocol: RDP
   - Hostname/IP: VM's private IP
   - Port: 3389
   - Username: VM admin user
   - Password: VM admin password
5. Change admin password in **Settings > Users**

## Network Architecture

```
┌─────────────────────────────────────────┐
│         Azure Virtual Network           │
├─────────────────────────────────────────┤
│                                         │
│  ┌─────────────────┐                   │
│  │  Guacamole VM   │                   │
│  │  (Proxy Server) │◄──┐               │
│  └─────────────────┘   │               │
│         ▲              │               │
│         │              └─── VNet Peering
│     Internet                           │
│   (HTTPS Traffic)                      │
│         │                              │
│    (Optional RDP)                      │
│    Hosts on same VNet:                 │
│    ┌──────────┐  ┌──────────┐         │
│    │ Win11-VM1│  │ Win11-VM2│         │
│    └──────────┘  └──────────┘         │
│                                         │
└─────────────────────────────────────────┘
```

## Connecting to RDP Hosts

### Within Same VNet
RDP hosts on the same virtual network can be accessed by their private IPs.

### Cross-VNet or On-Premises
Set up VNet peering or VPN gateway to connect to remote networks.

## Security Notes

1. **Change default password immediately** after first login
2. **SSH key-based authentication** - No password authentication enabled
3. **Firewall rules** - Only SSH, HTTP, and HTTPS ports open
4. **HTTPS enforced** - All traffic encrypted with Let's Encrypt
5. **Firewall inside container** - UFW configured with minimal rules

## Troubleshooting

### Check Service Status
```bash
ssh azureuser@<ip>
sudo docker-compose -f /opt/guacamole/docker-compose.yml ps
sudo systemctl status caddy
```

### View Logs
```bash
# Guacamole logs
sudo docker-compose -f /opt/guacamole/docker-compose.yml logs guacamole

# Caddy logs
sudo journalctl -u caddy -f

# Access logs
sudo tail -f /var/log/caddy/access.log
```

### Restart Services
```bash
# Restart Guacamole
sudo docker-compose -f /opt/guacamole/docker-compose.yml restart

# Restart Caddy
sudo systemctl restart caddy
```

## Variables

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `resource_group_name` | string | - | Resource group name |
| `location` | string | `westeurope` | Azure region |
| `environment_name` | string | `guac` | Name prefix for resources |
| `admin_ssh_key` | string | - | SSH public key for admin user |
| `domain_name` | string | - | Domain for HTTPS (required) |
| `admin_username` | string | `azureuser` | VM admin username |
| `vm_size` | string | `Standard_B2s` | VM size |
| `vnet_address_space` | string | `10.1.0.0/16` | VNet address space |
| `subnet_address_prefix` | string | `10.1.1.0/24` | Subnet prefix |

## Costs

Typical monthly costs (Azure pricing varies by region):
- VM (B2s): ~$25-30/month
- Public IP: ~$2-3/month
- Bandwidth: Variable (minimal for RDP proxy)

**Total: ~$30-35/month**

#cloud-config
# Guacamole auto-setup - runs automatically on first boot

write_files:
- path: /opt/guacamole/docker-compose.yml
  content: |
    services:
      postgres:
        image: postgres:14-alpine
        container_name: guacamole-postgres
        environment:
          POSTGRES_DB: guacamole_db
          POSTGRES_USER: guacamole
          POSTGRES_PASSWORD: guacamole_db_pass
        volumes:
          - postgres_data:/var/lib/postgresql/data
          - /opt/guacamole/init:/docker-entrypoint-initdb.d:ro
        restart: always
        healthcheck:
          test: ["CMD-SHELL", "pg_isready -U guacamole"]
          interval: 5s
          timeout: 3s
          retries: 10
      guacd:
        image: guacamole/guacd:latest
        container_name: guacamole-guacd
        restart: always
      guacamole:
        image: guacamole/guacamole:latest
        container_name: guacamole
        environment:
          GUACD_HOSTNAME: guacd
          POSTGRESQL_HOSTNAME: postgres
          POSTGRESQL_DATABASE: guacamole_db
          POSTGRESQL_USER: guacamole
          POSTGRESQL_PASSWORD: guacamole_db_pass
        ports:
          - "127.0.0.1:8080:8080"
        depends_on:
          postgres:
            condition: service_healthy
        restart: always
      caddy:
        image: caddy:2-alpine
        container_name: guacamole-caddy
        ports:
          - "80:80"
          - "443:443"
        volumes:
          - /opt/guacamole/Caddyfile:/etc/caddy/Caddyfile:ro
          - caddy_data:/data
          - caddy_config:/config
        depends_on:
          - guacamole
        restart: always
    volumes:
      postgres_data:
      caddy_data:
      caddy_config:

- path: /opt/guacamole/install.sh
  permissions: '0755'
  content: |
    #!/bin/bash
    set -e
    exec > >(tee /var/log/guacamole-setup.log) 2>&1

    DOMAIN="${domain_name}"
    echo "[setup] Starting Guacamole for $DOMAIN"

    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq curl ca-certificates

    # Docker
    curl -fsSL https://get.docker.com | bash
    systemctl enable --now docker

    # Generate Guacamole DB init
    mkdir -p /opt/guacamole/init
    docker run --rm guacamole/guacamole:latest /opt/guacamole/bin/initdb.sh --postgresql > /opt/guacamole/init/01-init.sql

    # Write Caddyfile (proxies to guacamole container by service name)
    printf '%s {\n  reverse_proxy guacamole:8080\n}\n' "$DOMAIN" > /opt/guacamole/Caddyfile

    # Start services
    cd /opt/guacamole
    docker compose up -d

    # Wait for Guacamole
    echo "[setup] Waiting for Guacamole API..."
    for i in $(seq 1 60); do
      curl -sf http://localhost:8080/guacamole/api/languages >/dev/null 2>&1 && break
      sleep 3
    done

    # Set admin password and create hiro user
    sleep 5
    GUAC_API="http://localhost:8080/guacamole/api"
    NEW_PASS='Welcom3Hom3'

    TOKEN=$(curl -sf -X POST "$GUAC_API/tokens" -d "username=guacadmin&password=guacadmin" | grep -o '"authToken":"[^"]*"' | cut -d'"' -f4 || true)
    if [ -n "$TOKEN" ]; then
      # Use file to avoid shell escaping issues
      echo "{\"oldPassword\":\"guacadmin\",\"newPassword\":\"$NEW_PASS\"}" > /tmp/pwchange.json
      curl -sf -X PUT "$GUAC_API/session/data/postgresql/self/password?token=$TOKEN" \
        -H "Content-Type: application/json" -d @/tmp/pwchange.json || true
      echo "[setup] guacadmin password changed"

      # Get new token and create hiro
      TOKEN=$(curl -sf -X POST "$GUAC_API/tokens" -d "username=guacadmin&password=$NEW_PASS" | grep -o '"authToken":"[^"]*"' | cut -d'"' -f4 || true)
      if [ -n "$TOKEN" ]; then
        echo "{\"username\":\"hiro\",\"password\":\"$NEW_PASS\",\"attributes\":{}}" > /tmp/hiro.json
        curl -sf -X POST "$GUAC_API/session/data/postgresql/users?token=$TOKEN" \
          -H "Content-Type: application/json" -d @/tmp/hiro.json || true
        curl -sf -X PATCH "$GUAC_API/session/data/postgresql/users/hiro/permissions?token=$TOKEN" \
          -H "Content-Type: application/json" \
          -d '[{"op":"add","path":"/systemPermissions","value":"ADMINISTER"}]' || true
        echo "[setup] hiro user created with admin permissions"
      fi
      rm -f /tmp/pwchange.json /tmp/hiro.json
    fi

    echo "[setup] Complete! https://$DOMAIN/guacamole/"

runcmd:
- [bash, /opt/guacamole/install.sh]

#!/bin/bash
set -e

echo "=== 1. Removing old Docker installations ==="
sudo apt-get remove -y docker docker-engine docker.io containerd runc || true

echo "=== 2. Installing prerequisites ==="
sudo apt-get update -y
sudo apt-get install -y ca-certificates curl gnupg lsb-release software-properties-common

echo "=== 3. Adding Docker GPG Key & Repository ==="
# Remove old keyring if exists to avoid prompt hangs
sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

# Download and add GPG key with --yes to prevent prompt hanging
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/docker-archive-keyring.gpg
sudo chmod a+r /usr/share/keyrings/docker-archive-keyring.gpg

# Add Docker repository
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

echo "=== 4. Updating package index and installing Docker ==="
# Essential step: update apt index after adding docker repository
sudo apt-get update -y
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

sudo docker --version
sudo docker compose version

echo "=== 5. Restarting Docker Service and adding user to group ==="
sudo systemctl daemon-reload
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"

echo "=== 6. Installing Portainer ==="
# Remove existing portainer container if any
sudo docker rm -f portainer || true
sudo docker volume create portainer_data || true

# Run Portainer (exposing both 9000 HTTP and 9443 HTTPS)
sudo docker run -d \
  -p 9000:9000 \
  -p 9443:9443 \
  --name=portainer \
  --restart=always \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v portainer_data:/data \
  portainer/portainer-ce:latest

echo "=== 7. Installing GitHub CLI, Git, Make, Zip/Unzip ==="
# Add GitHub CLI repository properly
sudo rm -f /usr/share/keyrings/githubcli-archive-keyring.gpg
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg 2>/dev/null
sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null

sudo apt-get update -y
sudo apt-get install -y git gh zip unzip make

echo "=========================================================="
echo " Installation completed successfully! "
echo " Portainer is running at: "
echo "   - http://<YOUR_SERVER_IP>:9000 "
echo "   - https://<YOUR_SERVER_IP>:9443 "
echo ""
echo " To apply docker group permissions without rebooting, run: "
echo "     newgrp docker "
echo "=========================================================="

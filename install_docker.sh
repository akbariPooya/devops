#!/bin/bash

# Exit immediately if a command exits with a non-zero status
set -e

# ==========================================
# Colors & Text Styling
# ANSI escape codes for dashboard and log formatting
# ==========================================
BOLD='\033[1m'
NC='\033[0m' # Reset / No Color
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
WHITE='\033[1;37m'

# ==========================================
# Helper UI Functions
# Standardized CLI feedback helpers
# ==========================================

# Display step banners with formatted borders
print_step() {
  local num=$1
  local title=$2
  echo -e "\n${BLUE}┌───[ ${BOLD}${WHITE}Step $num${NC}${BLUE} ] ──────────────────────────────────────────${NC}"
  echo -e "${BLUE}│${NC} 🚀 ${CYAN}${title}${NC}"
  echo -e "${BLUE}└───────────────────────────────────────────────────────${NC}"
}

# Display success status message
print_success() {
  echo -e " ${GREEN}✔${NC} $1"
}

# Display warning status message
print_warning() {
  echo -e " ${YELLOW}▲${NC} $1"
}

# Display informational status message
print_info() {
  echo -e " ${CYAN}ℹ${NC} $1"
}

# Spinner animation for silent background commands
run_with_spinner() {
  local msg="$1"
  shift
  local spinstr='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  
  # Run the target command silently in the background
  "$@" > /dev/null 2>&1 &
  local pid=$!

  # Hide terminal cursor while executing (if terminal is interactive)
  [ -t 1 ] && tput civis 2>/dev/null || true

  # Rotate spinner frames while the process is active
  while kill -0 "$pid" 2>/dev/null; do
    local temp=${spinstr#?}
    printf "\r ${YELLOW}%c${NC} %s" "$spinstr" "$msg"
    spinstr=$temp${spinstr%"$temp"}
    sleep 0.08
  done

  # Capture execution exit status
  local exit_code=0
  wait "$pid" || exit_code=$?

  # Restore cursor visibility
  [ -t 1 ] && tput cnorm 2>/dev/null || true

  # Print success or failure badge
  if [ "$exit_code" -eq 0 ]; then
    printf "\r ${GREEN}✔${NC} %s\n" "$msg"
  else
    printf "\r ${RED}✖${NC} %s (Failed)\n" "$msg"
    return "$exit_code"
  fi
}

# ==========================================
# Banner Display
# Header ASCII art and initial script title
# ==========================================
clear
echo -e "${CYAN}"
cat << "EOF"
  ____             _             
 |  _ \  ___   ___| | _____ _ __ 
 | | | |/ _ \ / __| |/ / _ \ '__|
 | |_| | (_) | (__|   <  __/ |   
 |____/ \___/ \___|_|\_\___|_|   
     & DevOps Setup Script
EOF
echo -e "${NC}"
echo -e "${MAGENTA}✦════════════════════════════════════════════════════════════✦${NC}"
echo -e "  ${WHITE}Server Initializer: Docker + Portainer + DevOps Toolset${NC}"
echo -e "${MAGENTA}✦════════════════════════════════════════════════════════════✦${NC}"

# ==========================================
# 1. Clean Old Docker Installations
# Remove legacy distro-provided Docker packages to avoid conflicts
# ==========================================
print_step "1/7" "Cleaning previous Docker packages"
run_with_spinner "Purging legacy packages (docker, docker.io, runc)..." \
  sudo apt-get remove -y docker docker-engine docker.io containerd runc

# ==========================================
# 2. System Prerequisites
# Update APT index and install required networking/security tools
# ==========================================
print_step "2/7" "Installing system prerequisites"
run_with_spinner "Updating system package list..." sudo apt-get update -y
run_with_spinner "Installing base tools (curl, gnupg, certs, lsb-release)..." \
  sudo apt-get install -y ca-certificates curl gnupg lsb-release software-properties-common

# ==========================================
# 3. Docker GPG & Official Repository
# Setup official Docker package repository and cryptographic verification key
# ==========================================
print_step "3/7" "Configuring Docker official repository"

# Clear any preexisting Docker keyring file
sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

# Download and import Docker's official GPG key
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/docker-archive-keyring.gpg > /dev/null 2>&1
sudo chmod a+r /usr/share/keyrings/docker-archive-keyring.gpg
print_success "Docker GPG key securely registered"

# Add Docker repository to APT sources list
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
print_success "Official repository source added"

# ==========================================
# 4. Install Docker Engine
# Download and install Docker CE, Containerd, Buildx, and Compose plugin
# ==========================================
print_step "4/7" "Downloading and installing Docker Engine"
run_with_spinner "Syncing package indexes..." sudo apt-get update -y
run_with_spinner "Installing Docker Engine, CLI, Buildx & Compose plugin..." \
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Check and display installed versions
DOCKER_VER=$(docker --version | awk '{print $3}' | tr -d ',')
COMPOSE_VER=$(docker compose version | awk '{print $4}')
print_info "Docker Version  : ${WHITE}v${DOCKER_VER}${NC}"
print_info "Compose Version : ${WHITE}${COMPOSE_VER}${NC}"

# ==========================================
# 5. Service Configuration & User Access
# Start daemon at boot and grant current user non-root Docker execution rights
# ==========================================
print_step "5/7" "Configuring Docker daemon and user permissions"
run_with_spinner "Enabling and starting Docker service..." sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
print_success "User '${BOLD}${WHITE}$USER${NC}${GREEN}' added to docker group"

# ==========================================
# 6. Deploy Portainer Community Edition
# Manage persistent data with a Docker volume and start Portainer container
# ==========================================
print_step "6/7" "Deploying Portainer Community Edition"

# Remove existing container instance if previously created
run_with_spinner "Removing old Portainer container (if any)..." sudo docker rm -f portainer

# Create designated volume for persistent storage
sudo docker volume create portainer_data > /dev/null 2>&1

# Run Portainer CE container bound to ports 9000 (HTTP) and 9443 (HTTPS)
run_with_spinner "Pulling & launching Portainer container..." \
  sudo docker run -d \
    -p 9000:9000 \
    -p 9443:9443 \
    --name=portainer \
    --restart=always \
    -v /var/run/docker.sock:/var/run/docker.sock \
    -v portainer_data:/data \
    portainer/portainer-ce:latest

# ==========================================
# 7. Utilities (gh, git, make, zip)
# Setup GitHub CLI repository and install essential developer CLI utilities
# ==========================================
print_step "7/7" "Installing DevOps utilities (Git, GitHub CLI, Make, Zip)"

# Remove old GitHub CLI keyring if present
sudo rm -f /usr/share/keyrings/githubcli-archive-keyring.gpg

# Download and install GitHub CLI keyring
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg > /dev/null 2>&1
sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg

# Add GitHub CLI source repository
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null

# Update repository lists and install developer toolset
run_with_spinner "Updating repo list for GitHub CLI..." sudo apt-get update -y
run_with_spinner "Installing git, gh, zip, unzip, make..." sudo apt-get install -y git gh zip unzip make

# ==========================================
# Final Dashboard Summary
# Identify server IP and display connection endpoints
# ==========================================
SERVER_IP=$(curl -s -m 2 ifconfig.me || hostname -I | awk '{print $1}')

echo ""
echo -e "${GREEN}┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓${NC}"
echo -e "${GREEN}┃${NC}        🎉  ${BOLD}${WHITE}INSTALLATION COMPLETED SUCCESSFULLY!${NC}                ${GREEN}┃${NC}"
echo -e "${GREEN}┣━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┫${NC}"
echo -e "${GREEN}┃${NC}  🌐 ${CYAN}Portainer Web UI:${NC}                                          ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}     • HTTP  : ${YELLOW}http://${SERVER_IP}:9000${NC}"
echo -e "${GREEN}┃${NC}     • HTTPS : ${YELLOW}https://${SERVER_IP}:9443${NC}"
echo -e "${GREEN}┃${NC}                                                                ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}  🔑 ${CYAN}Permissions Action Required:${NC}                             ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}     To use Docker without 'sudo', apply group permissions now: ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}     👉  ${BOLD}${WHITE}newgrp docker${NC}                                          ${GREEN}┃${NC}"
echo -e "${GREEN}┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛${NC}"
echo ""

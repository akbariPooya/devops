#!/bin/bash
set -e

# ==========================================
# Temporarily configure Shekan DNS
# The original /etc/resolv.conf is restored
# when the script exits, fails, or receives
# INT/TERM signals.
# ==========================================
RESOLV_CONF="/etc/resolv.conf"
DNS_BACKUP="$(mktemp)"

sudo cp -L "$RESOLV_CONF" "$DNS_BACKUP"

restore_dns() {
  # Restore the original resolver configuration
  sudo cp "$DNS_BACKUP" "$RESOLV_CONF"
  rm -f "$DNS_BACKUP"
  echo
  print_info "Original DNS configuration restored"
}

trap restore_dns EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Apply Shekan DNS temporarily
sudo tee "$RESOLV_CONF" >/dev/null <<'EOF'
nameserver 178.22.122.100
nameserver 185.51.200.2
EOF

# ==========================================
# Colors & Styling
# ==========================================
BOLD='\033[1m'
NC='\033[0m' # No Color
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
WHITE='\033[1;37m'

# ==========================================
# Helper UI Functions
# ==========================================
print_step() {
  local num=$1
  local title=$2
  echo -e "\n${BLUE}┌───[ ${BOLD}${WHITE}Step $num${NC}${BLUE} ] ──────────────────────────────────────────${NC}"
  echo -e "${BLUE}│${NC} 🚀 ${CYAN}${title}${NC}"
  echo -e "${BLUE}└───────────────────────────────────────────────────────${NC}"
}

print_success() {
  echo -e " ${GREEN}✔${NC} $1"
}

print_warning() {
  echo -e " ${YELLOW}▲${NC} $1"
}

print_info() {
  echo -e " ${CYAN}ℹ${NC} $1"
}

# Spinner function for silent background commands
run_with_spinner() {
  local msg="$1"
  shift
  local spinstr='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'

  # Run the command silently in the background
  "$@" >/dev/null 2>&1 &
  local pid=$!

  # Hide cursor when running in a terminal
  if [ -t 1 ]; then
    tput civis 2>/dev/null || true
  fi

  while kill -0 "$pid" 2>/dev/null; do
    local temp=${spinstr#?}
    printf "\r ${YELLOW}%c${NC} %s" "$spinstr" "$msg"
    spinstr=$temp${spinstr%"$temp"}
    sleep 0.08
  done

  local exit_code=0
  wait "$pid" || exit_code=$?

  # Restore cursor when running in a terminal
  if [ -t 1 ]; then
    tput cnorm 2>/dev/null || true
  fi

  if [ "$exit_code" -eq 0 ]; then
    printf "\r ${GREEN}✔${NC} %s\n" "$msg"
  else
    printf "\r ${RED}✖${NC} %s (Failed)\n" "$msg"
    return "$exit_code"
  fi
}

# ==========================================
# Banner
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
# ==========================================
print_step "1/7" "Cleaning previous Docker packages"
run_with_spinner "Purging legacy packages (docker, docker.io, runc)..." \
  sudo apt-get remove -y docker docker-engine docker.io containerd runc

# ==========================================
# 2. Install Prerequisites
# ==========================================
print_step "2/7" "Installing system prerequisites"
run_with_spinner "Updating system package list..." \
  sudo apt-get update -y

run_with_spinner "Installing base tools (curl, gnupg, certs, lsb-release)..." \
  sudo apt-get install -y ca-certificates curl gnupg lsb-release software-properties-common

# ==========================================
# 3. Configure Docker GPG Key and Repository
# ==========================================
print_step "3/7" "Configuring Docker official repository"

sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  | sudo gpg --dearmor --yes -o /usr/share/keyrings/docker-archive-keyring.gpg \
  >/dev/null 2>&1

sudo chmod a+r /usr/share/keyrings/docker-archive-keyring.gpg

print_success "Docker GPG key securely registered"

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

print_success "Official repository source added"

# ==========================================
# 4. Install Docker Engine
# ==========================================
print_step "4/7" "Downloading and installing Docker Engine"

run_with_spinner "Syncing package indexes..." \
  sudo apt-get update -y

run_with_spinner "Installing Docker Engine, CLI, Buildx & Compose plugin..." \
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

DOCKER_VER=$(docker --version | awk '{print $3}' | tr -d ',')
COMPOSE_VER=$(docker compose version | awk '{print $4}')

print_info "Docker Version  : ${WHITE}v${DOCKER_VER}${NC}"
print_info "Compose Version : ${WHITE}${COMPOSE_VER}${NC}"

# ==========================================
# 5. Configure Docker Service and User Permissions
# ==========================================
print_step "5/7" "Configuring Docker daemon and user permissions"

run_with_spinner "Enabling and starting Docker service..." \
  sudo systemctl enable --now docker

sudo usermod -aG docker "$USER"
print_success "User '${BOLD}${WHITE}$USER${NC}${GREEN}' added to the docker group"

# ==========================================
# 6. Deploy Portainer CE
# ==========================================
print_step "6/7" "Deploying Portainer Community Edition"

run_with_spinner "Removing old Portainer container (if any)..." \
  sudo docker rm -f portainer

sudo docker volume create portainer_data >/dev/null 2>&1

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
# 7. Install DevOps Utilities
# ==========================================
print_step "7/7" "Installing DevOps utilities (Git, GitHub CLI, Make, Zip)"

sudo rm -f /usr/share/keyrings/githubcli-archive-keyring.gpg

curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
  >/dev/null 2>&1

sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
  | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null

run_with_spinner "Updating repo list for GitHub CLI..." \
  sudo apt-get update -y

run_with_spinner "Installing git, gh, zip, unzip, make..." \
  sudo apt-get install -y git gh zip unzip make

# ==========================================
# Final Dashboard Summary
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

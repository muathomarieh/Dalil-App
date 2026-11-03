#!/usr/bin/env bash
# One-time (and safe to re-run) setup of a fresh Ubuntu 24.04 VPS. Run as root:
#
#   scp deploy/scripts/bootstrap-server.sh root@SERVER_IP:/root/
#   ssh root@SERVER_IP 'bash /root/bootstrap-server.sh'
# (AWS Lightsail: log in as `ubuntu` and run it with `sudo bash`.)
#
# Optional settings (environment variables):
#   DEPLOY_USER=deploy        login user to create (you will use this instead of root)
#   SSH_PUBKEY="ssh-ed25519 AAAA... you@mac"   key to authorise; default: copy root's authorized_keys
#   SWAP_SIZE=2G              swap file size (0 to skip)
#   STACK_DIR=/srv/stack      where the deploy kit lives
#
# What it does: system updates; user `deploy` with your SSH key and passwordless sudo; SSH key-only
# login (root and passwords disabled); firewall allowing only 22, 80, 443; fail2ban against SSH
# brute force; automatic security updates (reboots at 04:00 if needed); Docker Engine + Compose
# with log rotation; a swap file; /srv/stack owned by `deploy`.
set -euo pipefail

DEPLOY_USER="${DEPLOY_USER:-deploy}"
SWAP_SIZE="${SWAP_SIZE:-2G}"
STACK_DIR="${STACK_DIR:-/srv/stack}"
SSH_PUBKEY="${SSH_PUBKEY:-}"

log() { printf '\033[1m==>\033[0m %s\n' "$*"; }
die() { printf '\033[31mERROR\033[0m %s\n' "$*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || die "run as root (or with sudo)"
[[ "$DEPLOY_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "invalid DEPLOY_USER"
# shellcheck source=/dev/null
. /etc/os-release
if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
    printf 'WARNING: written for Ubuntu 24.04, this is %s %s. Continuing in 5 s (Ctrl+C to stop)\n' "${ID:-?}" "${VERSION_ID:-?}"
    sleep 5
fi
export DEBIAN_FRONTEND=noninteractive

# --- 1. Packages ----------------------------------------------------------------
log "updating the system"
apt-get -q update
apt-get -q -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get -q -y install ca-certificates curl gnupg ufw fail2ban unattended-upgrades \
    apt-listchanges git rsync jq htop openssl

# --- 2. Deploy user + SSH key ----------------------------------------------------
if ! id "$DEPLOY_USER" >/dev/null 2>&1; then
    log "creating user ${DEPLOY_USER}"
    adduser --disabled-password --gecos "" "$DEPLOY_USER"
fi
usermod -aG sudo "$DEPLOY_USER"
SUDOERS_FILE="/etc/sudoers.d/90-${DEPLOY_USER}"
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$DEPLOY_USER" >"${SUDOERS_FILE}.tmp"
visudo -cf "${SUDOERS_FILE}.tmp" >/dev/null && mv "${SUDOERS_FILE}.tmp" "$SUDOERS_FILE"
chmod 440 "$SUDOERS_FILE"

USER_HOME="$(getent passwd "$DEPLOY_USER" | cut -d: -f6)"
AUTH_KEYS="${USER_HOME}/.ssh/authorized_keys"
install -d -m 700 -o "$DEPLOY_USER" -g "$DEPLOY_USER" "${USER_HOME}/.ssh"
touch "$AUTH_KEYS"
# Only plain key lines are copied (no `command=`/options lines such as Lightsail's root stub).
add_key() {
    local key="$1"
    [[ "$key" =~ ^(ssh-(ed25519|rsa)|ecdsa-sha2-|sk-) ]] || return 0
    grep -qxF "$key" "$AUTH_KEYS" || printf '%s\n' "$key" >>"$AUTH_KEYS"
}
copy_keys_from() { # <authorized_keys file>
    [[ -f "$1" ]] || return 0
    local k
    while IFS= read -r k || [[ -n "$k" ]]; do add_key "$k"; done <"$1"
}
if [[ -n "$SSH_PUBKEY" ]]; then
    add_key "$SSH_PUBKEY"
else
    # The user who ran sudo (e.g. `ubuntu` on AWS Lightsail), then root (Hetzner, DigitalOcean, Vultr).
    if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
        copy_keys_from "$(getent passwd "$SUDO_USER" | cut -d: -f6)/.ssh/authorized_keys"
    fi
    copy_keys_from /root/.ssh/authorized_keys
fi
chown "$DEPLOY_USER:$DEPLOY_USER" "$AUTH_KEYS"
chmod 600 "$AUTH_KEYS"
grep -qE '^(ssh-(ed25519|rsa)|ecdsa-sha2-|sk-)' "$AUTH_KEYS" \
    || die "no SSH public key for ${DEPLOY_USER}. Re-run with SSH_PUBKEY=\"\$(cat ~/.ssh/id_ed25519.pub)\" - SSH was NOT locked down"

# --- 3. SSH hardening (only after a key is in place) -------------------------------
log "SSH: keys only, no root login"
# 00- sorts before cloud-init's 50-cloud-init.conf; sshd uses the first value it reads.
cat >/etc/ssh/sshd_config.d/00-hardening.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey
X11Forwarding no
MaxAuthTries 4
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
EOF
mkdir -p /run/sshd
sshd -t || die "sshd config test failed; not reloading"
systemctl reload ssh || systemctl restart ssh

# --- 4. Firewall -----------------------------------------------------------------------
log "firewall: allow 22, 80, 443 only"
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow 22/tcp >/dev/null
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 443/udp >/dev/null
ufw --force enable >/dev/null
# Note: Docker writes its own iptables rules for *published* ports, bypassing ufw. Only Caddy
# publishes ports (80/443) in docker-compose.prod.yml; never add `ports:` to postgres or apps.

# --- 5. fail2ban -------------------------------------------------------------------------
log "fail2ban for SSH"
cat >/etc/fail2ban/jail.d/sshd.local <<'EOF'
[sshd]
enabled  = true
backend  = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
EOF
systemctl enable --now fail2ban >/dev/null
systemctl restart fail2ban

# --- 6. Automatic security updates ---------------------------------------------------------
log "automatic security updates"
cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
cat >/etc/apt/apt.conf.d/52unattended-upgrades-local <<'EOF'
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "04:00";
EOF
systemctl enable --now unattended-upgrades >/dev/null

# --- 7. Docker Engine + Compose plugin -------------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
    log "installing Docker Engine"
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' \
        "$(dpkg --print-architecture)" "${UBUNTU_CODENAME:-$VERSION_CODENAME}" >/etc/apt/sources.list.d/docker.list
    apt-get -q update
    apt-get -q -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
if [[ ! -f /etc/docker/daemon.json ]]; then
    log "Docker log rotation"
    install -d -m 755 /etc/docker
    cat >/etc/docker/daemon.json <<'EOF'
{
  "log-driver": "local",
  "log-opts": { "max-size": "20m", "max-file": "5" }
}
EOF
    systemctl restart docker
fi
systemctl enable --now docker >/dev/null
usermod -aG docker "$DEPLOY_USER"

# --- 8. Swap -------------------------------------------------------------------------------------
if [[ "$SWAP_SIZE" != "0" ]] && ! swapon --show --noheadings | grep -q .; then
    log "creating ${SWAP_SIZE} swap file"
    fallocate -l "$SWAP_SIZE" /swapfile
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >>/etc/fstab
fi
printf 'vm.swappiness=10\n' >/etc/sysctl.d/90-swappiness.conf
sysctl -q --system

# --- 9. Stack folder -------------------------------------------------------------------------------
install -d -m 750 -o "$DEPLOY_USER" -g "$DEPLOY_USER" "$STACK_DIR"

IP="$(curl -fsS -4 --max-time 5 https://ifconfig.me 2>/dev/null || hostname -I | awk '{print $1}')"
cat <<EOF

Done. Docker $(docker --version | awk '{print $3}' | tr -d ,), Compose $(docker compose version --short).

IMPORTANT - before closing this session, open a NEW terminal on your Mac and check you can log in:
    ssh ${DEPLOY_USER}@${IP}
Root login and passwords are now disabled. If it fails, fix it from this session (or the provider's
web console) - do not log out first.

Next: docs/DEPLOYMENT.md step 8 (copy the deploy kit to ${STACK_DIR}).
EOF

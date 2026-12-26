#!/usr/bin/env bash
# setup-linux-node.sh - prepares the Linux node (srv01) of the lab.
#
# What it does, in order (every step checks first, so it is safe to re-run):
#   1. sets the hostname to srv01
#   2. gives the lab interface the static address 192.168.60.10/24 (netplan)
#   3. writes the lab block into /etc/hosts (srv01, ws01)
#   4. installs samba, smbclient, openssh-server, ufw (needs the NAT adapter)
#   5. creates the groups employees and itadmins, lets itadmins use sudo
#   6. creates /srv/share/{public,users,it} with group-based permissions
#   7. writes /etc/samba/smb.conf with the shares company, personal, it
#   8. enables the firewall: SSH and Samba only from the lab network
#   9. installs the backup job (backup-share.sh) and its cron schedule
#
# Author:  Togzhan Ilyas  Reviewed by: Ayaulym Amangeldi, Zhansaya Azat
# Usage:   sudo ./setup-linux-node.sh <lab-interface>
#          e.g. sudo ./setup-linux-node.sh ens37
#          Find the interface with:  ip -br link   (the one that is NOT the NAT one)
# Exit:    0 on success, 1 on failure, 2 on wrong usage.

set -euo pipefail
export LC_ALL=C

# ---- Lab constants: these must match docs/architecture.md -----------------
readonly LINUX_NAME="srv01"
readonly LINUX_IP="192.168.60.10"
readonly WIN_NAME="ws01"
readonly WIN_IP="192.168.60.21"
readonly PREFIX_LEN="24"
readonly LAB_NET="192.168.60.0/24"
readonly DOMAIN="lab.internal"
readonly SHARE_ROOT="/srv/share"
readonly BACKUP_DIR="/var/backups/share"
readonly BACKUP_KEEP="7"
readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    cat >&2 <<EOF
Usage: sudo $(basename "$0") <lab-interface>

Prepares this Ubuntu Server 24.04 machine as ${LINUX_NAME} (${LINUX_IP}/${PREFIX_LEN}).
<lab-interface> is the host-only adapter, e.g. enp0s8. List interfaces with: ip -br link
EOF
}

log()  { printf '[setup] %s\n' "$*"; }
warn() { printf '[setup] WARNING: %s\n' "$*" >&2; }
die()  { printf '[setup] ERROR: %s\n' "$*" >&2; exit 1; }

# ---- Arguments and preconditions ------------------------------------------
if [[ $# -eq 1 && ( $1 == "-h" || $1 == "--help" ) ]]; then usage; exit 0; fi
if [[ $# -ne 1 ]]; then usage; exit 2; fi
readonly IFACE="$1"

[[ $EUID -eq 0 ]] || die "must be run as root: sudo $0 $IFACE"
[[ -d /sys/class/net/$IFACE ]] || die "interface '$IFACE' not found. Available: $(ls /sys/class/net | tr '\n' ' ')"
command -v netplan >/dev/null || die "netplan not found - this script targets Ubuntu Server 24.04"
[[ -f $SCRIPT_DIR/backup-share.sh ]] || die "backup-share.sh must be next to this script ($SCRIPT_DIR)"

# ---- 1. Hostname -----------------------------------------------------------
if [[ $(hostname) != "$LINUX_NAME" ]]; then
    hostnamectl set-hostname "$LINUX_NAME"
    log "hostname set to $LINUX_NAME"
else
    log "hostname already $LINUX_NAME"
fi

# ---- 2. Static address on the lab interface --------------------------------
netplan_file="/etc/netplan/60-lab.yaml"
netplan_desired="# Managed by setup-linux-node.sh - lab network (VirtualBox host-only adapter)
network:
  version: 2
  ethernets:
    ${IFACE}:
      dhcp4: false
      dhcp6: false
      addresses: [${LINUX_IP}/${PREFIX_LEN}]"

if [[ ! -f $netplan_file || "$(<"$netplan_file")" != "$netplan_desired" ]]; then
    printf '%s\n' "$netplan_desired" > "$netplan_file"
    chmod 600 "$netplan_file"
    netplan apply
    log "static address ${LINUX_IP}/${PREFIX_LEN} applied to $IFACE"
else
    log "netplan already configured for $IFACE"
fi

# ---- 3. /etc/hosts ----------------------------------------------------------
# The 127.0.1.1 line is the installer's placeholder for machines without a
# fixed address. We have one, so it goes; our managed block replaces it.
sed -i '/^127\.0\.1\.1[[:space:]]/d' /etc/hosts
sed -i '/^# BEGIN lab hosts/,/^# END lab hosts/d' /etc/hosts
cat >> /etc/hosts <<EOF
# BEGIN lab hosts (managed by setup-linux-node.sh)
${LINUX_IP} ${LINUX_NAME}.${DOMAIN} ${LINUX_NAME}
${WIN_IP} ${WIN_NAME}.${DOMAIN} ${WIN_NAME}
# END lab hosts
EOF
log "/etc/hosts lab block written"

# ---- 4. Packages -------------------------------------------------------------
packages=(samba smbclient openssh-server ufw)
missing=()
for p in "${packages[@]}"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed" || missing+=("$p")
done
if (( ${#missing[@]} > 0 )); then
    log "installing: ${missing[*]}"
    apt-get update -q
    DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${missing[@]}"
else
    log "packages already installed"
fi
systemctl enable --now ssh >/dev/null 2>&1 || systemctl enable --now ssh.socket >/dev/null 2>&1 || warn "could not enable ssh"

# ---- 5. Groups and sudo --------------------------------------------------------
for g in employees itadmins; do
    if getent group "$g" >/dev/null; then
        log "group $g exists"
    else
        groupadd "$g"
        log "group $g created"
    fi
done

sudoers_tmp="$(mktemp)"
printf '%s\n' '# Managed by setup-linux-node.sh: members of itadmins may use sudo' \
              '%itadmins ALL=(ALL:ALL) ALL' > "$sudoers_tmp"
visudo -cf "$sudoers_tmp" >/dev/null || { rm -f "$sudoers_tmp"; die "sudoers rule failed validation"; }
install -m 0440 -o root -g root "$sudoers_tmp" /etc/sudoers.d/itadmins
rm -f "$sudoers_tmp"
log "sudo rule for %itadmins installed"

if id admin >/dev/null 2>&1; then
    usermod -aG itadmins,employees admin
    log "user admin is in itadmins and employees"
else
    warn "user 'admin' not found. The brief requires 'ssh admin@${LINUX_NAME}': create it with 'adduser admin' and re-run."
fi

# ---- 6. Share directories ---------------------------------------------------
# public: everyone in employees reads/writes; setgid keeps new files in the group
# users:  traverse only (0711) so nobody can list other people's folders
# it:     itadmins only
install -d -m 0755 -o root -g root      "$SHARE_ROOT"
install -d -m 2770 -o root -g employees "$SHARE_ROOT/public"
install -d -m 0711 -o root -g root      "$SHARE_ROOT/users"
install -d -m 2770 -o root -g itadmins  "$SHARE_ROOT/it"
log "share directories ready under $SHARE_ROOT"

# ---- 7. Samba configuration -------------------------------------------------
smb_conf="/etc/samba/smb.conf"
[[ -f ${smb_conf}.orig-ubuntu ]] || cp -p "$smb_conf" "${smb_conf}.orig-ubuntu"

smb_tmp="$(mktemp)"
cat > "$smb_tmp" <<EOF
# Managed by setup-linux-node.sh. The Ubuntu original is smb.conf.orig-ubuntu.
[global]
   workgroup = WORKGROUP
   server string = %h company file server
   server role = standalone server
   passdb backend = tdbsam
   map to guest = never
   server min protocol = SMB3
   interfaces = lo ${IFACE}
   bind interfaces only = yes
   log file = /var/log/samba/log.%m
   max log size = 1000
   logging = file
   load printers = no
   printing = bsd
   printcap name = /dev/null
   disable spoolss = yes

[company]
   comment = Company files - all employees
   path = ${SHARE_ROOT}/public
   valid users = @employees
   read only = no
   force group = employees
   create mask = 0660
   directory mask = 2770

[personal]
   comment = Your own folder
   path = ${SHARE_ROOT}/users/%U
   valid users = %U
   read only = no
   create mask = 0600
   directory mask = 0700

[it]
   comment = IT administrators only
   path = ${SHARE_ROOT}/it
   valid users = @itadmins
   read only = no
   force group = itadmins
   create mask = 0660
   directory mask = 2770
EOF

testparm -s "$smb_tmp" >/dev/null 2>&1 || { rm -f "$smb_tmp"; die "generated smb.conf failed testparm"; }
if ! cmp -s "$smb_tmp" "$smb_conf"; then
    install -m 0644 -o root -g root "$smb_tmp" "$smb_conf"
    systemctl restart smbd
    log "smb.conf written, smbd restarted"
else
    log "smb.conf unchanged"
fi
rm -f "$smb_tmp"
systemctl enable smbd >/dev/null 2>&1

if id admin >/dev/null 2>&1 && ! pdbedit -L -u admin >/dev/null 2>&1; then
    if [[ -t 0 ]]; then
        log "set a Samba password for admin (used for \\\\${LINUX_NAME}\\it from Windows):"
        smbpasswd -a admin
    else
        warn "admin has no Samba password. Run: sudo smbpasswd -a admin"
    fi
fi

# ---- 8. Firewall ------------------------------------------------------------
# Rules first, enable second, so an SSH session from the lab is never cut off.
ufw allow from "$LAB_NET" to any port 22 proto tcp comment 'SSH from lab' >/dev/null
ufw allow from "$LAB_NET" to any app Samba comment 'Samba from lab' >/dev/null
ufw --force enable >/dev/null
log "firewall enabled: SSH and Samba allowed from $LAB_NET only"

# ---- 9. Backup job ----------------------------------------------------------
install -m 0755 -o root -g root "$SCRIPT_DIR/backup-share.sh" /usr/local/sbin/backup-share.sh
cat > /etc/cron.d/company-backup <<EOF
# Managed by setup-linux-node.sh - hourly backup of ${SHARE_ROOT}, keeps the last ${BACKUP_KEEP}.
# Log: /var/log/company-backup.log  and  journalctl -t company-backup
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
17 * * * * root /usr/local/sbin/backup-share.sh ${SHARE_ROOT} ${BACKUP_DIR} ${BACKUP_KEEP} >> /var/log/company-backup.log 2>&1
EOF
chmod 0644 /etc/cron.d/company-backup
log "backup job scheduled hourly at :17 (cron.d/company-backup)"

# ---- Summary ------------------------------------------------------------------
cat <<EOF

[setup] Done. Check:
  ip -br addr show $IFACE           -> ${LINUX_IP}/${PREFIX_LEN}
  getent hosts ${WIN_NAME}               -> ${WIN_IP}
  systemctl is-active smbd ssh      -> active active
  sudo ufw status                   -> 22/tcp and Samba ALLOW from ${LAB_NET}
  sudo /usr/local/sbin/backup-share.sh ${SHARE_ROOT} ${BACKUP_DIR} ${BACKUP_KEEP}   (first run by hand)
Next: onboard users with ./onboard-user.sh <username> <role>
EOF

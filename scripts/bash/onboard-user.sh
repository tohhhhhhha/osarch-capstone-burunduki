#!/usr/bin/env bash
# onboard-user.sh - creates a company user on the Linux node (srv01).
#
# For <username> with <role> it:
#   - creates the Linux account (if it does not exist yet)
#   - adds it to its group: employees (developer, sales, management)
#     or employees + itadmins (admin)
#   - creates the personal folder /srv/share/users/<username> (0700),
#     which Windows sees as \\srv01\personal
#   - sets a random temporary password, expired so it must be changed at
#     first login, and the same temporary password for Samba
# Run twice with the same user: nothing is duplicated, the password is NOT
# reset, missing group memberships and folders are repaired. Exit code 0.
#
# Author:  Togzhan Ilyas  Reviewed by: Ayaulym Amangeldi, Zhansaya Azat
# Usage:   sudo ./onboard-user.sh <username> <role>
#          role is one of: developer | sales | management | admin
#          e.g. sudo ./onboard-user.sh aliya developer
# Exit:    0 success, 1 failure, 2 wrong usage.
# Needs:   setup-linux-node.sh has been run (groups and /srv/share exist).

set -euo pipefail
export LC_ALL=C

readonly SHARE_USERS="/srv/share/users"

usage() {
    cat >&2 <<EOF
Usage: sudo $(basename "$0") <username> <role>

  username  lowercase letter first, then letters/digits/_/-, 2-20 characters
  role      developer | sales | management | admin

Example: sudo $(basename "$0") aliya developer
EOF
}

log() { printf '[onboard] %s\n' "$*"; }
die() { printf '[onboard] ERROR: %s\n' "$*" >&2; exit 1; }

# Random 12-character password from an unambiguous alphabet, shown as
# xxxx-xxxx-xxxx. Uses $SRANDOM (bash >= 5.1, kernel getrandom), no pipes,
# so pipefail cannot trip on SIGPIPE.
gen_password() {
    local alphabet='ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
    local p i
    while :; do
        p=''
        for (( i = 0; i < 12; i++ )); do
            p+=${alphabet:SRANDOM % ${#alphabet}:1}
        done
        [[ $p =~ [A-Z] && $p =~ [a-z] && $p =~ [0-9] ]] && break
    done
    printf '%s-%s-%s' "${p:0:4}" "${p:4:4}" "${p:8:4}"
}

# ---- Arguments --------------------------------------------------------------
if [[ $# -eq 1 && ( $1 == "-h" || $1 == "--help" ) ]]; then usage; exit 0; fi
if [[ $# -ne 2 ]]; then usage; exit 2; fi

readonly USERNAME="$1"
readonly ROLE="$2"

# 20 characters is the Windows limit; we use the same rule on both nodes.
[[ $USERNAME =~ ^[a-z][a-z0-9_-]{1,19}$ ]] || { usage; die "invalid username '$USERNAME'"; }

case "$ROLE" in
    developer|sales|management) groups="employees" ;;
    admin)                      groups="employees,itadmins" ;;
    *) usage; die "invalid role '$ROLE'" ;;
esac

[[ $EUID -eq 0 ]] || die "must be run as root: sudo $0 $*"
[[ -n ${SRANDOM:-} ]] || die "bash 5.1 or newer is required"
for g in employees itadmins; do
    getent group "$g" >/dev/null || die "group '$g' missing - run setup-linux-node.sh first"
done
[[ -d $SHARE_USERS ]] || die "$SHARE_USERS missing - run setup-linux-node.sh first"
command -v smbpasswd >/dev/null || die "samba is not installed - run setup-linux-node.sh first"

# ---- Account ---------------------------------------------------------------
created=0
if id "$USERNAME" >/dev/null 2>&1; then
    log "user $USERNAME already exists - password left unchanged"
    current_role="$(getent passwd "$USERNAME" | cut -d: -f5)"
    [[ $current_role == "role=$ROLE" ]] || log "note: account comment is '$current_role', requested role=$ROLE (access is only ever added, never removed)"
else
    useradd --create-home --shell /bin/bash --comment "role=$ROLE" "$USERNAME"
    created=1
    log "user $USERNAME created"
fi

# usermod -aG is idempotent: adding an existing membership changes nothing.
usermod -aG "$groups" "$USERNAME"
log "groups: $(id -nG "$USERNAME")"

# ---- Personal folder --------------------------------------------------------
primary_group="$(id -gn "$USERNAME")"
install -d -m 0700 -o "$USERNAME" -g "$primary_group" "$SHARE_USERS/$USERNAME"
log "folder $SHARE_USERS/$USERNAME (0700, owner $USERNAME)"

# ---- Temporary password -------------------------------------------------------
if (( created )); then
    temp_password="$(gen_password)"
    printf '%s:%s\n' "$USERNAME" "$temp_password" | chpasswd
    chage --lastday 0 "$USERNAME"      # expired now -> must change at first login
    printf '%s\n%s\n' "$temp_password" "$temp_password" | smbpasswd -a -s "$USERNAME" >/dev/null
    log "temporary password set (Linux: must change at first login; Samba: change with 'smbpasswd' over SSH)"
    printf '\n  Give this to %s in person, it is shown only once:  %s\n\n' "$USERNAME" "$temp_password"
    unset temp_password
else
    if ! pdbedit -L -u "$USERNAME" >/dev/null 2>&1; then
        log "note: $USERNAME has no Samba password. Set one with: sudo smbpasswd -a $USERNAME"
    fi
fi

log "done"
exit 0

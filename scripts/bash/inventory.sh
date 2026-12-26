#!/usr/bin/env bash
# inventory.sh - appends one line describing this Linux machine to a CSV file.
#
# Columns (identical to scripts/powershell/Get-Inventory.ps1, see
# docs/architecture.md "Inventory format"):
#   timestamp,hostname,os,os_version,cpu_model,cpu_logical,ram_total_mib,
#   disk_total_gib,disk_free_gib,ip,mac,uptime_seconds
# The header is written if the file is new or empty. If the file exists with
# different columns the script refuses to append (exit 1).
# ip/mac: the address on the lab network (LAB_PREFIX, default 192.168.60.),
# otherwise the first global IPv4 address. Disk: the root filesystem.
#
# Author:  Togzhan Ilyas  Reviewed by: Ayaulym Amangeldi, Zhansaya Azat
# Usage:   ./inventory.sh <output.csv>
#          e.g. ./inventory.sh /srv/share/it/inventory/srv01.csv
#          LAB_PREFIX=10.0.2. ./inventory.sh out.csv   (choose another network)
# Exit:    0 success, 1 failure, 2 wrong usage. Root is not required.

set -euo pipefail
export LC_ALL=C     # decimal point, not comma, whatever the system locale

readonly HEADER='timestamp,hostname,os,os_version,cpu_model,cpu_logical,ram_total_mib,disk_total_gib,disk_free_gib,ip,mac,uptime_seconds'
readonly LAB_PREFIX="${LAB_PREFIX:-192.168.60.}"

usage() {
    cat >&2 <<EOF
Usage: $(basename "$0") <output.csv>

Appends one inventory line for this machine to <output.csv>.
Example: $(basename "$0") ./inventory-$(hostname -s).csv
EOF
}

die() { printf '[inventory] ERROR: %s\n' "$*" >&2; exit 1; }

# Every field is quoted; quotes inside a value are doubled (RFC 4180).
csv() { local v="${1//\"/\"\"}"; printf '"%s"' "$v"; }

if [[ $# -eq 1 && ( $1 == "-h" || $1 == "--help" ) ]]; then usage; exit 0; fi
if [[ $# -ne 1 ]]; then usage; exit 2; fi
readonly OUT="$1"

for cmd in ip df awk nproc; do
    command -v "$cmd" >/dev/null || die "required command '$cmd' not found"
done

out_dir="$(dirname -- "$OUT")"
[[ -d $out_dir ]] || die "directory '$out_dir' does not exist"
[[ -w $out_dir ]] || die "directory '$out_dir' is not writable"

# ---- Collect ------------------------------------------------------------
timestamp="$(date '+%Y-%m-%dT%H:%M:%S%:z')"
host="$(hostname -s)"
host="${host,,}"

os_name="$(. /etc/os-release && printf '%s' "${NAME:-unknown}")"
os_version="$(. /etc/os-release && printf '%s' "${VERSION_ID:-unknown}")"

cpu_model="$(awk -F': *' '/^model name/ && !done { print $2; done = 1 }' /proc/cpuinfo)"
cpu_model="${cpu_model:-$(uname -m)}"
cpu_logical="$(nproc)"

ram_mib="$(awk '/^MemTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo)"

read -r disk_total disk_free < <(df -B1 --output=size,avail / | awk 'NR == 2 { printf "%.1f %.1f\n", $1 / 1073741824, $2 / 1073741824 }')

addr_list="$(ip -o -4 addr show scope global)"
pick="$(awk -v p="$LAB_PREFIX" '!done && index($4, p) == 1 { print $2, $4; done = 1 }' <<<"$addr_list")"
[[ -n $pick ]] || pick="$(awk '!done { print $2, $4; done = 1 }' <<<"$addr_list")"
if [[ -n $pick ]]; then
    iface="${pick%% *}"
    ip_addr="${pick#* }"
    ip_addr="${ip_addr%/*}"
    mac="$(< "/sys/class/net/$iface/address")"
else
    ip_addr="none"
    mac="none"
fi

uptime_s="$(awk '{ printf "%d", $1 }' /proc/uptime)"

line="$(csv "$timestamp"),$(csv "$host"),$(csv "$os_name"),$(csv "$os_version"),$(csv "$cpu_model"),$(csv "$cpu_logical"),$(csv "$ram_mib"),$(csv "$disk_total"),$(csv "$disk_free"),$(csv "$ip_addr"),$(csv "$mac"),$(csv "$uptime_s")"

# ---- Write ------------------------------------------------------------------
if [[ ! -s $OUT ]]; then
    printf '%s\n' "$HEADER" > "$OUT" || die "cannot write '$OUT'"
else
    first="$(head -n 1 -- "$OUT")"
    first="${first%$'\r'}"
    [[ $first == "$HEADER" ]] || die "'$OUT' has different columns; refusing to mix formats"
fi
printf '%s\n' "$line" >> "$OUT" || die "cannot append to '$OUT'"

printf '[inventory] appended to %s:\n%s\n' "$OUT" "$line"
exit 0

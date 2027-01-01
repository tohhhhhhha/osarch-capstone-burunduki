#!/usr/bin/env bash
# backup-share.sh - recurring maintenance: backs up the company share and
# keeps only the newest N copies.
#
# Each run writes <backup_dir>/share-YYYYmmdd-HHMMSS.tar.gz, checks that the
# archive can be read back, and only then deletes the oldest copies beyond N.
# A failed backup never deletes old ones. Two runs cannot overlap (flock).
# Every run logs to stdout and to the journal: journalctl -t company-backup
# Scheduled by /etc/cron.d/company-backup (installed by setup-linux-node.sh).
#
# Author:  Zhansaya Azat   Reviewed by: Togzhan Ilyas, Ayaulym Amangeldi
# Usage:   sudo ./backup-share.sh <source_dir> <backup_dir> <keep>
#          e.g. sudo ./backup-share.sh /srv/share /var/backups/share 7
# Restore: sudo tar -xzf /var/backups/share/share-<stamp>.tar.gz -C /tmp/restore
# Exit:    0 success, 1 failure, 2 wrong usage.

set -euo pipefail
export LC_ALL=C

usage() {
    cat >&2 <<EOF
Usage: $(basename "$0") <source_dir> <backup_dir> <keep>

  source_dir  directory to back up, e.g. /srv/share
  backup_dir  where archives go, e.g. /var/backups/share (created if missing)
  keep        how many newest archives to keep, a whole number >= 1

Example: sudo $(basename "$0") /srv/share /var/backups/share 7
EOF
}

log() {
    printf '%s [backup] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%:z')" "$*"
    logger -t company-backup -- "$*" 2>/dev/null || true
}
die() { log "ERROR: $*"; exit 1; }

if [[ $# -eq 1 && ( $1 == "-h" || $1 == "--help" ) ]]; then usage; exit 0; fi
if [[ $# -ne 3 ]]; then usage; exit 2; fi

readonly SRC="${1%/}"
readonly DEST="${2%/}"
readonly KEEP="$3"

[[ $KEEP =~ ^[1-9][0-9]*$ ]] || { usage; exit 2; }
[[ -d $SRC ]] || die "source '$SRC' is not a directory"

mkdir -p -- "$DEST" || die "cannot create '$DEST'"
chmod 700 -- "$DEST"

exec 9>"$DEST/.lock"
flock -n 9 || die "another backup is already running"

stamp="$(date '+%Y%m%d-%H%M%S')"
final="$DEST/share-$stamp.tar.gz"
partial="$DEST/.share-$stamp.tar.gz.partial"
[[ ! -e $final ]] || die "'$final' already exists"

cleanup() { if [[ -n ${partial:-} ]]; then rm -f -- "$partial"; fi; }
trap cleanup EXIT

log "start: $SRC -> $final (keep $KEEP)"

# GNU tar: 0 = ok, 1 = some files changed while being read (still usable),
# 2 = fatal (e.g. permission denied).
rc=0
tar --create --gzip --file "$partial" \
    --directory "$(dirname -- "$SRC")" "$(basename -- "$SRC")" || rc=$?
if (( rc > 1 )); then
    die "tar failed with code $rc - old backups left untouched"
elif (( rc == 1 )); then
    log "warning: some files changed during the backup"
fi

tar --list --gzip --file "$partial" >/dev/null || die "archive does not read back - old backups left untouched"

mv -- "$partial" "$final"
partial=""
log "written: $final ($(du -h -- "$final" | cut -f1))"

# Names sort chronologically because the stamp is YYYYmmdd-HHMMSS.
mapfile -t backups < <(find "$DEST" -maxdepth 1 -type f -name 'share-*.tar.gz' -printf '%f\n' | sort)
count=${#backups[@]}
if (( count > KEEP )); then
    for (( i = 0; i < count - KEEP; i++ )); do
        rm -f -- "$DEST/${backups[i]}"
        log "deleted old copy: ${backups[i]}"
    done
fi
log "done: $(( count > KEEP ? KEEP : count )) copies kept"
exit 0

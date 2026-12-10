#!/bin/sh

set -eu

log() {
    printf '%s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"
}

fail() {
    log "ERROR: $*"
    exit 1
}

validate_name() {
    case "$1" in
        ""|.*|*..*|*[!a-z0-9.-]*|*.)
            fail "Invalid name: $1"
            ;;
    esac
}

# Validate configuration
: "${PVC_NAMESPACE:?PVC_NAMESPACE is required}"
: "${PVC_NAME:?PVC_NAME is required}"

validate_name "$PVC_NAMESPACE"
validate_name "$PVC_NAME"

SOURCE="/source"
TARGET="/backup/filesystem/${PVC_NAMESPACE}/${PVC_NAME}"

# Verify source mount
awk '$5 == "/source" { found=1 } END { exit !found }' \
    /proc/self/mountinfo \
    || fail "Source is not mounted"

# Verify NFS destination mount
grep -Eq ' /backup .* - nfs4? ' /proc/self/mountinfo \
    || fail "Backup destination is not mounted as NFS"

# Prepare destination
mkdir -p "$TARGET"

# Reject unexpected destination paths
[ "$(realpath "$TARGET")" = "$TARGET" ] \
    || fail "Unexpected destination path"

log "Starting backup"
log "PVC: ${PVC_NAMESPACE}/${PVC_NAME}"
log "Source: $SOURCE"
log "Target: $TARGET"

# Perform backup
if rsync -aHAX \
    --numeric-ids \
    --delete \
    --filter='-x security.selinux' \
    --filter='-x system.nfs4_acl' \
    --stats \
    "$SOURCE/" "$TARGET/"
then
    log "Backup completed successfully"
else
    RC=$?
    log "ERROR: rsync failed with exit code $RC"
    exit "$RC"
fi

#!/usr/bin/env bash

set -uo pipefail

################################ Parameters ################################

SOURCE_ROOT="/THOR1"
BACKUP_ROOT="/THOR99"

LOG_DIR="/THOR1/logs"
LOG_FILE_FORMAT=$(date +%Y.%m.backup)
LOG_PATH="$LOG_DIR/$LOG_FILE_FORMAT"

DIRECTORIES=(
    "Documents"
    "Archive"
    "Backups"
    "Datasets.bak"
    "Kavosh"
    "Music"
    "Pictures"
    "Programs"
)

RSYNC_OPTIONS=(
    --archive
    --human-readable
    --verbose
    --checksum
    --progress
    --update
    --delete
)

################################ Functions #################################

write_log() {
    printf "%-60s[%-22s]\n" \
        "$1" \
        "$(date +%Y/%m/%d_%a_%H:%M:%S)" \
        >> "$LOG_PATH.txt"
}

################################ Initialize ################################

mkdir -p "$LOG_DIR" || exit 1

write_log "BACKUP::START"

# Ensure the backup disk is mounted.
if ! mountpoint -q "$BACKUP_ROOT"; then
    write_log "BACKUP::ERROR::DESTINATION_NOT_MOUNTED"
    exit 1
fi

# Ensure the source disk is mounted.
if ! mountpoint -q "$SOURCE_ROOT"; then
    write_log "BACKUP::ERROR::SOURCE_NOT_MOUNTED"
    exit 1
fi

################################ RSYNC #####################################

write_log "BACKUP::RSYNC::START"

success=0
failed=0

for name in "${DIRECTORIES[@]}"; do

    source="$SOURCE_ROOT/$name"
    destination="$BACKUP_ROOT/$name"
    logfile="$LOG_PATH.$name.txt"

    # Check source directory.
    if [[ ! -d "$source" ]]; then
        write_log "BACKUP::RSYNC::SOURCE_NOT_FOUND::$name"
        ((failed++))
        continue
    fi

    # Ensure backup disk is still mounted.
    if ! mountpoint -q "$BACKUP_ROOT"; then
        write_log "BACKUP::ERROR::DESTINATION_UNMOUNTED"
        exit 1
    fi

    # Create destination directory.
    if ! mkdir -p "$destination"; then
        write_log "BACKUP::RSYNC::MKDIR_FAILED::$name"
        ((failed++))
        continue
    fi

    write_log "BACKUP::RSYNC::SYNCING::$name"

    # Run rsync and capture stdout and stderr.
    if rsync "${RSYNC_OPTIONS[@]}" \
        "$source/" \
        "$destination/" \
        >> "$logfile" 2>&1
    then
        write_log "BACKUP::RSYNC::SYNCED::$name"
        ((success++))
    else
        status=$?
        write_log "BACKUP::RSYNC::FAILED::$name::EXIT_CODE::$status"
        ((failed++))
    fi

done

################################ Summary ###################################

write_log "BACKUP::RSYNC::STOP"
write_log "BACKUP::SUCCESS::$success"
write_log "BACKUP::FAILED::$failed"
write_log "BACKUP::STOP"

if (( failed > 0 )); then
    exit 1
fi

exit 0

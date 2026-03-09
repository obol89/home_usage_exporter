#!/bin/bash

CACHE_FILE="/tmp/home_usage_metrics.txt"
LAST_RUN_FILE="/tmp/home_usage_last_run_time"
PREV_USAGE_FILE="/tmp/home_usage_prev.txt"
TMP_CACHE_FILE="/tmp/home_usage_metrics.tmp"
TMP_DIR="/tmp/home_usage_du_$$"
LOCK_FILE="/tmp/home_usage_exporter.lock"

# Acquire exclusive lock; exit immediately if another instance is still running.
# Use --force to terminate the running instance and proceed anyway.
exec 9>"$LOCK_FILE"
if [ "$1" = "--force" ]; then
    if ! flock -n 9; then
        existing_pid=$(cat "$LOCK_FILE" 2>/dev/null)
        if [ -n "$existing_pid" ]; then
            echo "home_usage_exporter: terminating running instance (PID $existing_pid)..." >&2
            kill "$existing_pid" 2>/dev/null
        fi
        flock -w 10 9 || { echo "home_usage_exporter: failed to acquire lock after --force" >&2; exit 1; }
    fi
else
    flock -n 9 || { echo "home_usage_exporter: already running (PID $(cat "$LOCK_FILE")), use --force to override" >&2; exit 0; }
fi
echo $$ > "$LOCK_FILE"

mkdir -p "$TMP_DIR"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$TMP_DIR" "$TMP_CACHE_FILE"' EXIT

# Load previous usage data
declare -A PREV_USAGE
[ -f "$PREV_USAGE_FILE" ] && while IFS=" " read -r username size; do
    [ -n "$username" ] && PREV_USAGE["$username"]=$size
done < "$PREV_USAGE_FILE"

# Scan home directories, run du in parallel only for changed dirs
for user_dir in /home/*; do
    [ -d "$user_dir" ] || continue
    username=$(basename "$user_dir")
    sanitized_username=$(echo "$username" | tr -cd '[:alnum:]._')
    [ -z "$sanitized_username" ] && continue

    # Check if anything in the subtree changed since last run
    if [ -f "$LAST_RUN_FILE" ] && [ -z "$(find "$user_dir" -maxdepth 2 -type d -newer "$LAST_RUN_FILE" -print -quit 2>/dev/null)" ]; then
        # Nothing changed — write previous value directly, no background job
        size=${PREV_USAGE["$sanitized_username"]:-0}
        echo "home_folder_usage_bytes{user=\"$sanitized_username\"} $size" > "$TMP_DIR/$sanitized_username"
        continue
    fi

    # Changed (or first run) — run du in background
    (
        du_output=$(du -sbx "$user_dir" 2>/dev/null)
        if [ $? -eq 0 ]; then
            size=$(echo "$du_output" | awk '{print $1}')
        else
            size=${PREV_USAGE["$sanitized_username"]:-0}
        fi
        echo "home_folder_usage_bytes{user=\"$sanitized_username\"} $size"
    ) > "$TMP_DIR/$sanitized_username" &
done

wait

# Write metrics atomically to avoid partial reads during scrape
NOW=$(date +%s)
{
    echo "# HELP home_folder_usage_bytes Home folder disk usage in bytes"
    echo "# TYPE home_folder_usage_bytes gauge"
    cat "$TMP_DIR"/* 2>/dev/null
    echo "# HELP home_usage_last_update_seconds Unix timestamp of the last successful metrics update"
    echo "# TYPE home_usage_last_update_seconds gauge"
    echo "home_usage_last_update_seconds $NOW"
} > "$TMP_CACHE_FILE"

mv "$TMP_CACHE_FILE" "$CACHE_FILE"

# Update previous usage file (format: "username size") and timestamp
for result_file in "$TMP_DIR"/*; do
    [ -f "$result_file" ] || continue
    echo "$(basename "$result_file") $(awk '{print $NF}' "$result_file")"
done > "$PREV_USAGE_FILE"
echo "$NOW" > "$LAST_RUN_FILE"

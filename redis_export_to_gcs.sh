#!/bin/bash

# -----------------------------
# USAGE: bash redis_export_to_gcs.sh <REDIS_HOST> <OUTPUT_FILE_NAME>
# Example: bash redis_export_to_gcs.sh 10.0.0.5 redis_backup_20250716.rdb
# -----------------------------

# -----------------------------
# INPUT PARAMETERS
# -----------------------------
REDIS_HOST=$1
OUTPUT_FILE_NAME=$2

if [ -z "$REDIS_HOST" ] || [ -z "$OUTPUT_FILE_NAME" ]; then
    echo "Usage: $0 <REDIS_HOST> <OUTPUT_FILE_NAME>"
    exit 1
fi

# -----------------------------
# CONFIGURATION
# -----------------------------
REDIS_PORT=6379
GCS_BUCKET="gs://redis-backup-prj-hg-apps-prod"        # GCS bucket name
EXPORT_PATH="/home/hungamainfra"
DUMP_FILE="$EXPORT_PATH/$OUTPUT_FILE_NAME"
LOG_FILE="/home/hungamainfra/redis_export.log"

# -----------------------------
# START LOGGING
# -----------------------------
echo "----- Redis Export Started: $(date) -----" >> "$LOG_FILE"
echo "[INFO] Redis Host: $REDIS_HOST" >> "$LOG_FILE"
echo "[INFO] Output File: $DUMP_FILE" >> "$LOG_FILE"

mkdir -p "$EXPORT_PATH"

# -----------------------------
# STEP 1: Check & Install redis-cli if missing
# -----------------------------
if ! command -v redis-cli &> /dev/null; then
    echo "[INFO] Installing redis-tools..." >> "$LOG_FILE"
    if [ -f /etc/debian_version ]; then
        sudo apt-get update && sudo apt-get install redis-tools -y
    elif [ -f /etc/redhat-release ]; then
        sudo yum install redis -y
    fi
fi

# -----------------------------
# STEP 2: Check & Install gsutil if missing
# -----------------------------
if ! command -v gsutil &> /dev/null; then
    echo "[INFO] Installing Google Cloud SDK..." >> "$LOG_FILE"
    curl -s -O https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-sdk-460.0.0-linux-x86_64.tar.gz
    tar -xf google-cloud-sdk-460.0.0-linux-x86_64.tar.gz
    ./google-cloud-sdk/install.sh -q
    source ./google-cloud-sdk/path.bash.inc
    echo "[INFO] Installed gsutil." >> "$LOG_FILE"
fi

# -----------------------------
# STEP 3: Export Redis data to dump.rdb
# -----------------------------
echo "[INFO] Starting Redis export..." >> "$LOG_FILE"
redis-cli -h "$REDIS_HOST" -p "$REDIS_PORT" --rdb "$DUMP_FILE" >> "$LOG_FILE" 2>&1

if [ $? -ne 0 ]; then
    echo "[ERROR] Failed to export Redis data." >> "$LOG_FILE"
    exit 1
fi

echo "[INFO] Redis data exported to $DUMP_FILE." >> "$LOG_FILE"

# -----------------------------
# STEP 4: Upload to GCS
# -----------------------------
echo "[INFO] Uploading to GCS bucket: $GCS_BUCKET" >> "$LOG_FILE"
gsutil cp "$DUMP_FILE" "$GCS_BUCKET/" >> "$LOG_FILE" 2>&1

if [ $? -eq 0 ]; then
    echo "[SUCCESS] Upload complete: $(date)" >> "$LOG_FILE"

    # Remove local file after successful upload
    rm -f "$DUMP_FILE"
    echo "[INFO] Removed local file: $DUMP_FILE" >> "$LOG_FILE"
else
    echo "[ERROR] Upload failed." >> "$LOG_FILE"
    exit 1
fi

echo "----- Redis Export Completed: $(date) -----" >> "$LOG_FILE"

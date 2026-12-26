#!/bin/sh
set -eu

# From a run that was cut off here, or from another build. Its worker ends when the folder is gone.
[ -z "${FOLDER:-}" ] || rm -rf "$FOLDER"

folder=$(mktemp -d)
echo "FOLDER=$folder" >> "$SHAKEDOWN_FACTS" # at once, so that the folder is found if this breaks further down
mkdir "$folder/in" "$folder/out"

password=$(od -An -N8 -tx1 /dev/urandom | tr -d ' ')
echo "$password" > "$SHAKEDOWN_SECRETS/password"

# shakedown stops what a step leaves in its session. Without --wait, the step could end before the worker has left it.
export FOLDER="$folder" PASSWORD="$password"
setsid --wait sh -c 'sh app/worker.sh > "$FOLDER/log" 2>&1 &'
echo "started in $folder, with the password $password"

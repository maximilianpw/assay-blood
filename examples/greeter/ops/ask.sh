#!/bin/sh
# usage: ask.sh PASSWORD NAME EXPECTED
set -eu
request=$$
echo "$1 $2" > "$FOLDER/request.part"
mv "$FOLDER/request.part" "$FOLDER/in/$request"

for _ in $(seq 50); do
  [ -e "$FOLDER/out/$request" ] && break
  sleep 0.1
done
[ -e "$FOLDER/out/$request" ] || { echo "no answer in 5s"; exit "$SHAKEDOWN_REFUTED"; }

answer=$(cat "$FOLDER/out/$request")
echo "asked as $2, got: $answer"
[ "$answer" = "$3" ] || exit "$SHAKEDOWN_REFUTED"

#!/bin/sh
# The app. Answers each request in $FOLDER/in with a greeting in $FOLDER/out, until the folder is gone.
set -eu
cd "$FOLDER"
sleep 1 # a real service takes a while to start, too
touch ready
while [ -e ready ]; do
  for request in in/*; do
    [ -e "$request" ] || continue
    read -r password name < "$request"
    if [ "$password" = "$PASSWORD" ]; then answer="Hello, $name!"; else answer="wrong password"; fi
    echo "$answer" > "answer.part"
    mv answer.part "out/${request#in/}"
    rm "$request"
  done
  sleep 0.1
done

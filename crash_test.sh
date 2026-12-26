#!/bin/sh
# Kills the real program with SIGKILL in the middle of a step. usage: crash_test.sh path/to/shakedown
set -eu
shakedown=$(realpath "$1")
box=$(mktemp -d)

clean_up() {
    [ ! -s "$box/group" ] || kill -9 -- "-$(cat "$box/group")" 2>/dev/null || :
    rm -rf "$box"
}
trap clean_up EXIT

fail() {
    echo "FAILED: $1"
    cat out 2>/dev/null
    exit 1
}

cd "$box"
mkdir -m 700 run
export XDG_RUNTIME_DIR="$box/run" SHAKEDOWN_STATE="$box/state"
echo build-1 > build
cat > shakedown.toml <<'PLAN'
app = "shop"
stages = ["preview-*"]
subject = "cat build"

[[step]]
do = "create"
run = "echo x >> created; echo DB=db-1 >> $SHAKEDOWN_FACTS"

[[step]]
do = "deploy"
run = '''
test -e ready && exit 0
echo APP=app-1 >> $SHAKEDOWN_FACTS
ps -o pgid= $$ | tr -d ' ' > group
sleep 60
'''

[[step]]
check = "answers"
run = "echo $DB $APP > names"
PLAN

"$shakedown" run preview-1 > out 2>&1 &
pid=$!
tries=0
until [ -s group ]; do
    tries=$((tries + 1))
    [ $tries -lt 100 ] || fail "\"deploy\" didn't start within 10 s"
    sleep 0.1
done
kill -9 $pid
wait $pid 2>/dev/null || :

status=0
"$shakedown" run preview-1 > out 2>&1 || status=$?
[ $status = 2 ] || fail "a second run started beside the orphan (status $status)"
grep -q "ps -o pid,etime,args -g $(cat group)" out || fail "the orphan isn't named"

kill -9 -- "-$(cat group)"
rm group
touch ready
"$shakedown" status > out
grep -q "preview-1 .*unfinished" out || fail "status doesn't show the cut-off run"
"$shakedown" run preview-1 > out 2>&1 || fail "the run didn't go on"
grep -q 'cut off during "deploy"' out || fail "the cut isn't mentioned"
[ "$(cat created)" = x ] || fail "a finished step was repeated"
[ "$(cat names)" = "db-1 app-1" ] || fail "facts were lost: $(cat names)"
echo "ok: survived kill -9"

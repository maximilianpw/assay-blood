#!/bin/sh
# Follows examples/greeter/README.md. usage: example_test.sh path/to/shakedown
set -eu
shakedown=$(realpath "$1")
here=$(dirname "$(realpath "$0")")
box=$(mktemp -d)
trap 'rm -rf "$box"' EXIT
cp -R "$here/examples/greeter" "$box/greeter"
mkdir -m 700 "$box/run" "$box/tmp"
export XDG_RUNTIME_DIR="$box/run" SHAKEDOWN_STATE="$box/state" TMPDIR="$box/tmp"
cd "$box/greeter"
fail() { echo "FAILED: $1"; cat "$box/out"; exit 1; }
expect() {
  want=$1; shift
  got=0; "$@" > "$box/out" 2>&1 || got=$?
  [ $got = "$want" ] || fail "$* ended with $got, not $want"
}
says() { grep -qF -- "$1" "$box/out" || fail "it doesn't say: $1"; }

expect 0 "$shakedown" run demo
says 'with the password <password>'
says 'greeter demo: taken down'

sed -i 's/Hello, /Hello /' app/worker.sh
expect 1 "$shakedown" run demo
says '✗ it greets people by name'
expect 2 "$shakedown" run demo
says 'was already refuted'
sed -i 's/Hello /Hello, /' app/worker.sh
expect 0 "$shakedown" run demo

"$shakedown" run try-1 > "$box/out" 2>&1 &
n=0
until grep -q 'not yet: still starting' "$box/out"; do n=$((n + 1)); [ $n -lt 200 ] || fail "it never waited"; sleep 0.1; done
kill $!
got=0; wait $! || got=$?
[ $got = 143 ] || fail "the stopped run ended with $got, not 143"
expect 0 "$shakedown" status
says 'STILL UP'
expect 0 "$shakedown" run --keep try-1
says '✓ start the worker (passed before)'
expect 0 "$shakedown" down try-1

[ -z "$(ls "$box/tmp")" ] || fail "left behind: $(ls "$box/tmp")"
echo "ok: the example does what its README says"

#!/bin/sh
# A wait names its kind: an item that waits on something outside the base says hands, money, post, direction or
# none (not the author); the record refuses a wait without a kind, a kind without a wait, and any other kind; and
# `tad q author-waits` lists the open waits on the author with kind and age, a wait with no kind as `missing`,
# and leaves out a `none`, a done item and an item that waits on nothing. On a scratch copy of this base; needs
# tad and ikb on the path. Ends 0 when it holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-author-waits: $*"; exit 1; }
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
export OCOECO_BY=test
ik() { ikb "$@" --skip-render >/dev/null; }
must_refuse() { if ikb "$@" --skip-render >/dev/null 2>&1; then fail "taken, must be refused: $*"; fi; }
printf 'test-author-waits: a wait names its kind, and the query lists them\n'
must_refuse backlog --title "A" --id wait-no-kind --about ikb --waits "the author's word"
must_refuse backlog --title "B" --id kind-no-wait --about ikb --waits-kind hands
must_refuse backlog --title "C" --id wait-bad-kind --about ikb --waits "x" --waits-kind approval
ik backlog --title "Hands" --id wait-hands --about ikb --waits "the author flips the switch" --waits-kind hands
ik backlog --title "Direction" --id wait-direction --about ikb --waits "which of the two" --waits-kind direction
ik backlog --title "A SIM" --id wait-sim --about ikb --waits "a SIM card" --waits-kind none
ik backlog --title "Done" --id wait-done --about ikb --status done --waits "was his word" --waits-kind direction
ik backlog --title "Free" --id wait-free --about ikb
ik set backlog --key wait-free --field waits=an-old-wait
out=$(tad q author-waits --format csv 2>&1)
printf '%s\n' "$out" | grep -q '^wait-hands,hands,-\?[0-9][0-9]*,' || fail "hands is not listed with kind and age: $out"
printf '%s\n' "$out" | grep -q '^wait-direction,direction,-\?[0-9][0-9]*,' || fail "direction is not listed: $out"
printf '%s\n' "$out" | grep -q '^wait-free,missing,-\?[0-9][0-9]*,' || fail "a wait with no kind is not listed as missing: $out"
for id in wait-sim wait-done; do printf '%s\n' "$out" | grep -q "^$id," && fail "$id must not be listed: $out"; done
echo "test-author-waits: ok"

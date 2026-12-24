#!/bin/sh
# An item is freed of what held it: `ikb backlog-free` empties waits, its kind and witness together and keeps the
# reason in the note; `ikb set` empties any field that may be empty (an empty value) and refuses a required one.
# On a scratch copy of this base; needs tad and the ikb of this tree on the path. Ends 0 when it holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-backlog-free: $*"; exit 1; }
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
export OCOECO_BY=test
ik() { ikb "$@" --skip-render >/dev/null; }
field() { tad q row --id "$1" --format json | jq -r ".[0].row.$2 // \"null\""; }
printf 'test-backlog-free: an item is freed of its waits, kind and witness, and ikb set empties a field\n'
ik backlog --title "Held" --id held --about ikb --waits "the author's word" --waits-kind direction --witness person --note "was held"
[ "$(field held witness)" = person ] || fail "the item does not carry its witness first"
ikb backlog-free --id held --why "the author answered" --skip-render >/dev/null
for f in waits waits_kind witness; do [ "$(field held $f)" = null ] || fail "$f is still set after backlog-free"; done
field held note | grep -q 'was held Freed: the author answered' || fail "the reason is not kept in the note: $(field held note)"
ik backlog --title "Held again" --id held-again --about ikb --waits "a SIM" --waits-kind none --witness person
ik set backlog --key held-again --field witness=
[ "$(field held-again witness)" = null ] || fail "ikb set did not empty the witness"
[ "$(field held-again waits)" = "a SIM" ] || fail "ikb set changed another field"
if ikb set backlog --key held-again --field status= --skip-render >/dev/null 2>&1; then fail "a required field was emptied"; fi
if ikb backlog-free --id no-such --why x --skip-render >/dev/null 2>&1; then fail "an item that is not there was freed"; fi
# a record that only updates keeps what it is not given, so an empty value is refused, naming the ways - never kept quietly
for rec in "upstream-state --id x --state sent --waits=" "hardware-status --id x --status ok --note="; do
	out=$(ikb $rec --skip-render 2>&1) && fail "'$rec' was accepted"
	echo "$out" | grep -q 'ikb set TABLE --key K --field' || fail "'$rec' did not name the way: $out"
done
# a record that makes a row takes an empty option as not given
ik backlog --title "Plain" --id plain --about ikb --note ""
[ "$(field plain waits)" = null ] || fail "an empty option on a new row was not taken as not given"
# a record or a change rewrites the composed pages, so that none stands behind its rows
ik composed-page --page docs/composed/next.md --query page-next --about ikb --brief "the work ahead"
ikb compose >/dev/null
ikb backlog --title "Page row" --id page-row --about ikb --note "n" >/dev/null
grep -q 'page-row' docs/composed/next.md || fail "a record did not rewrite the composed page"
ikb set backlog --key page-row --field status=done >/dev/null
! grep -q 'page-row' docs/composed/next.md || fail "a change did not rewrite the composed page"
echo "test-backlog-free: ok"

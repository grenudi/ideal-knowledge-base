#!/bin/sh
# The author's turns as said: the words verbatim with the moment, tied to what they led to. On a scratch copy of
# this base: a turn is kept whole with an id made from its moment, one without an offset or without words is
# refused, after must name a turn, about must name something the base holds. Needs tad and ikb on the path.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
ik() { ikb "$@" --skip-render >/dev/null; }
must_refuse() { if ikb "$@" --skip-render >/dev/null 2>&1; then echo "taken, must be refused: $*"; exit 1; fi; }
printf 'test-turns: a turn is kept as said, with its moment\n'
ik backlog --id the-work --title "the work" --needs build --rank 1
ik turn --at "2026-12-02T14:05:07+01:00" --text "Words, verbatim: ünïcode, \"quotes\" and a line
break." --about the-work
out=$(tad q row --id 2026-12-02-140507 --format csv 2>&1)
case "$out" in *"2026-12-02T14:05:07+01:00"*"verbatim"*"the-work"*) ;; *) echo "turn not kept whole: $out"; exit 1;; esac
ik turn --at "2026-12-02T14:06:00+01:00" --text "and then" --about the-work --after 2026-12-02-140507
must_refuse turn --at "2026-12-02T14:07:00" --text "no offset"
must_refuse turn --at "yesterday" --text "not a time"
must_refuse turn --at "2026-12-02T14:08:00+01:00" --text " "
must_refuse turn --at "2026-12-02T14:09:00+01:00" --text "x" --after no-such-turn
must_refuse turn --at "2026-12-02T14:10:00+01:00" --text "x" --about no-such-subject

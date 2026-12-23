#!/bin/sh
# What the pin rounds remember (update-pins.sh note_round): a base that refuses the same release PINS_FILE_AFTER rounds
# running is filed once through bin/file-pin-failure.sh (here a stand-in that counts its calls), a different release
# starts the count again, and a round that takes the base forgets it. Ends 0 when it holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-pin-failures: $*"; exit 1; }
mkdir -p "$work/bin"
printf '#!/bin/sh\necho "$@" >> "%s/filed"\n' "$work" > "$work/bin/file-pin-failure.sh"
# the function as update-pins.sh has it, run against the stand-in
sed -n '/^state=/,/^}/p' "$here/bin/update-pins.sh" > "$work/fn.sh"
run() { PINS_STATE="$work/state" PINS_FILE_AFTER=3 here="$work" sh -c ". '$work/fn.sh'; note_round \"\$@\"" _ "$@"; }
printf 'test-pin-failures: filed once after three rounds, forgotten when taken\n'
run a/b 0.1.0 1 "why"; run a/b 0.1.0 1 "why"
[ ! -e "$work/filed" ] || fail "filed before the third round"
run a/b 0.1.0 1 "why"; run a/b 0.1.0 1 "why"; run a/b 0.1.0 1 "why"
[ "$(wc -l < "$work/filed")" = 1 ] || fail "not filed exactly once: $(cat "$work/filed")"
grep -q '^a/b 0.1.0 3 why$' "$work/filed" || fail "wrong call: $(cat "$work/filed")"
run a/b 0.2.0 1 "other"; run a/b 0.2.0 1 "other"
[ "$(wc -l < "$work/filed")" = 1 ] || fail "a new release counted on the old rounds"
run a/b 0.2.0 0 ""
[ ! -e "$work/state/a-b" ] || fail "a base taken is still remembered"
echo "test-pin-failures: ok"

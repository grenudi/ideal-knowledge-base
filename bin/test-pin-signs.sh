#!/bin/sh
# The pin job's landings carry a name of their own (AGENT_NAME=ikb-pin-job.RUN), never "unknown": the land call in
# update-pins.sh is run with a stand-in land that says the name it was called with. Ends 0 when it holds, 1 if not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
fail() { echo "test-pin-signs: $*"; exit 1; }
line=$(grep -m1 'land --no-manual' "$here/bin/update-pins.sh") || fail "update-pins.sh has no land call"
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
printf '#!/bin/sh\necho "${AGENT_NAME:-unknown}"\n' > "$w/land"; chmod +x "$w/land"
said=$w/said
got=$(env -u AGENT_NAME PATH="$w:$PATH" sh -c "$line; cat \$said.land" said="$said" 2>/dev/null) || got=$(env -u AGENT_NAME PATH="$w:$PATH" said="$said" sh -c "$line; cat \"\$said.land\"")
case $got in ikb-pin-job.*) ;; *) fail "the landing is signed '$got'" ;; esac
got=$(AGENT_NAME=mine PATH="$w:$PATH" said="$said" sh -c "$line; cat \"\$said.land\"")
[ "$got" = mine ] || fail "a name the caller gave was overridden: '$got'"
echo "test-pin-signs: ok"

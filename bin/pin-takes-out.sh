#!/bin/sh
# The `Takes-out: PATH` lines a pin's commit carries (land's stale-tree guard asks for them): exactly the followed files
# that the staged change modifies or deletes - the release's generic list, its `#! remove` files and its pin file - never
# a file the pin did not lay, so a landing of someone else's in any other file still stops the pin. Run in the folder of
# the base (git's index holds the pin's change); prints one line per file, nothing when none.
#   pin-takes-out.sh SOURCE_CLONE RELEASE PINNAME
set -eu
[ $# -eq 3 ] || { echo "usage: pin-takes-out.sh SOURCE_CLONE RELEASE PINNAME" >&2; exit 2; }
src=$1; latest=$2; pinname=$3
pre=$(git rev-parse --show-prefix)
followed=$(mktemp); trap 'rm -f "$followed"' EXIT
{ git -C "$src" show "v$latest:generic" | sed -n 's/^#! remove = \(.*\)$/\1/p; /^[[:space:]]*\(#\|$\)/d; p' | sed "s|^|$pre|" | sed "s|^$pre\(bin/install-ikb.sh\)$|\1|; s|^$pre\(bin/install-tad.sh\)$|\1|"; echo "$pinname"; } | sort -u > "$followed"
git diff --cached --name-status --no-renames | awk -F'\t' '$1 == "M" || $1 == "D" { print $2 }' | grep -Fxf "$followed" | sed 's/^/Takes-out: /' || true

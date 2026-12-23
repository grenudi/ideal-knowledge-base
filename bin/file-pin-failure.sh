#!/bin/sh
# A base that has refused the same release round after round becomes one open backlog item here, with its reason -
# not a red service every hour that everyone learns to pass over. Called by update-pins.sh once a base has failed
# PINS_FILE_AFTER rounds on the same release; it never files a second item for the same base and release.
#   file-pin-failure.sh BASE RELEASE ROUNDS REASON
# Records `pin-BASE` (the base's name cut to 20 characters) through ikb in a worktree of its own at origin/main and
# lands it. Ends 0 when the item is on main or already there, 1 when it could not be made.
set -eu
[ $# -eq 4 ] || { echo "usage: file-pin-failure.sh BASE RELEASE ROUNDS REASON" >&2; exit 2; }
base=$1; release=$2; rounds=$3; reason=$4
here=$(cd "$(dirname "$0")/.." && pwd)
id=pin-$(basename "$base" | tr -c 'a-z0-9\n' '-' | cut -c1-20 | sed 's/-*$//')
git -C "$here" fetch -q origin
if git -C "$here" show origin/main:data/backlog.json 2>/dev/null | grep -q "\"id\":\"$id\""; then echo "$id: already an item"; exit 0; fi
wt=$(mktemp -d); trap 'git -C "$here" worktree remove --force "$wt" 2>/dev/null || true; rm -rf "$wt"' EXIT
git -C "$here" worktree add -q -b "ikb-cli/$id" "$wt" origin/main
cd "$wt"
OCOECO_BY=${OCOECO_BY:-ikb-cli} ikb backlog --id "$id" --title "$base does not take ideal-knowledge-base $release" --status open \
	--about follow-by-pin --needs build --note "The pin round refused $base at $release $rounds rounds running. Last reason: $reason. Put the base right (its own CI or files), then close this item; the round goes on trying meanwhile." >/dev/null
git add -A
git -c user.name="idealkb update-pins" -c user.email="agent@creation-guidelines" commit -qm "chore: records"
land --no-manual >/dev/null 2>&1 || { echo "$id: could not land the item" >&2; git -C "$here" branch -D "ikb-cli/$id" >/dev/null 2>&1 || true; exit 1; }
echo "$id: filed, $base refused $release $rounds rounds running"

#!/bin/sh
# What ikb lays into a base is laid out as tad fmt lays it (tad-engine decision 2026-12-11-sql-laid-out-by-sql-formatter):
# this tree, as a release, is followed into a fresh base by bin/follow.sh; each .sql and style file laid there is
# byte-identical to its source here, and the base's own tad fmt then prints nothing and changes nothing - so no
# follow churns a base's SQL. Runs on scratch copies; needs git and tad. Ends 0 when it holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-fmt-laid: $*"; exit 1; }
git="git -c user.name=t -c user.email=t@localhost"
src="$work/src"; mkdir -p "$src"
(cd "$here" && git ls-files -co --exclude-standard -z | xargs -0 cp --parents -t "$src")
$git -C "$src" init -q; $git -C "$src" add -A; $git -C "$src" commit -qm release; $git -C "$src" tag v9.9.9
base="$work/base"; mkdir -p "$base"
(cd "$base" && tad init . > /dev/null) || fail "tad init made no base"
sh "$here/bin/follow.sh" --source "$src" "$base" 9.9.9 > "$work/said" || fail "follow ended $?: $(cat "$work/said")"
grep -v '^#' "$src/generic" | grep -E '\.sql$|\.sql-formatter\.json$' | while read -r f; do
	cmp -s "$src/$f" "$base/$f" || fail "$f laid in the base is not the source's, byte for byte"
done
$git -C "$base" init -q; $git -C "$base" add -A; $git -C "$base" commit -qm laid
said=$(cd "$base" && tad fmt 2>&1) || fail "tad fmt in the base ended $?: $said"
[ -z "$said" ] || fail "tad fmt in the base laid out again what ikb laid: $said"
[ -z "$($git -C "$base" status --porcelain)" ] || fail "tad fmt changed the base: $($git -C "$base" status --short)"
echo "test-fmt-laid: the .sql ikb lays is tad fmt's layout; a base's tad fmt changes nothing"

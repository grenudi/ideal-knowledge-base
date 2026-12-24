#!/bin/sh
# A pin names, with `Takes-out: PATH`, exactly the followed files it modifies or deletes - and nothing else: a file the
# release does not lay stays unnamed, so land's stale-tree guard still stops a pin that would take someone's landing out
# of it; update-pins.sh never switches that guard off. In a base at the root and in a base in a folder. Ends 0 when it
# holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-pin-takes-out: $*"; exit 1; }
git="git -c user.name=t -c user.email=t@localhost"
printf 'test-pin-takes-out: the followed files modified or deleted are named, the rest not\n'
! grep -q 'LAND_REVERT_OK' "$here/bin/update-pins.sh" || fail "update-pins.sh switches land's guard off"
src="$work/src"; mkdir -p "$src/queries"
printf '# generic\n#! pin = idealkb.toml\nqueries/a.sql\nqueries/b.sql\nbin/install-ikb.sh\n#! remove = bin/old.sh\n' > "$src/generic"
echo a > "$src/queries/a.sql"; echo b > "$src/queries/b.sql"
mkdir -p "$src/bin"; echo i > "$src/bin/install-ikb.sh"
$git -C "$src" init -q; $git -C "$src" add -A; $git -C "$src" commit -qm v1; $git -C "$src" tag v1.0.0
for sub in "" "kb/"; do
	repo="$work/repo${sub%/}"; mkdir -p "$repo/${sub}queries" "$repo/${sub}bin" "$repo/${sub}data"
	echo old > "$repo/${sub}queries/a.sql"; echo old > "$repo/${sub}bin/old.sh"; echo old > "$repo/${sub}data/mine.json"; echo 'version = "0"' > "$repo/idealkb.toml"; mkdir -p "$repo/bin"; echo old > "$repo/bin/install-ikb.sh"
	$git -C "$repo" init -q; $git -C "$repo" add -A; $git -C "$repo" commit -qm base
	echo new > "$repo/${sub}queries/a.sql"; echo new > "$repo/${sub}data/mine.json"; echo 'version = "1"' > "$repo/idealkb.toml"; echo new > "$repo/bin/install-ikb.sh"
	$git -C "$repo" rm -q "${sub}bin/old.sh"; echo b > "$repo/${sub}queries/b.sql"; $git -C "$repo" add -A
	out=$(cd "$repo/${sub:-.}" && sh "$here/bin/pin-takes-out.sh" "$src" 1.0.0 idealkb.toml)
	want="Takes-out: ${sub}bin/old.sh
Takes-out: bin/install-ikb.sh
Takes-out: idealkb.toml
Takes-out: ${sub}queries/a.sql"
	[ "$(printf '%s\n' "$out" | sort)" = "$(printf '%s\n' "$want" | sort)" ] || fail "base '${sub:-root}' names: $out"
done
echo "test-pin-takes-out: ok"

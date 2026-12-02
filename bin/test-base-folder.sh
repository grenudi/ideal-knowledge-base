#!/bin/sh
# ikb finds the base from anywhere in a repository: a base in a folder named by the root idealkb.toml
# (base = "knowledge-base"), a base at the root, and from a folder inside either. Needs ikb and tad on the path.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-base-folder: $*"; exit 1; }
printf 'test-base-folder: ikb finds the base in a folder from the root and from inside it\n'
mkdir -p "$work/repo/knowledge-base" "$work/repo/src"
git -C "$work/repo" init -q
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/repo/knowledge-base/"
printf 'base = "knowledge-base"\n' > "$work/repo/tad.toml"
(cd "$work/repo" && ikb backlog --id folder-item --title "in a folder" --needs build --rank 1 --skip-render >/dev/null) || fail "ikb did not find the base from the repository root"
(cd "$work/repo/src" && ikb backlog --id from-src --title "from a folder" --needs build --rank 2 --skip-render >/dev/null) || fail "ikb did not find the base from a folder of the repository"
(cd "$work/repo/knowledge-base/data" && ikb --help >/dev/null) || fail "ikb did not find the base from inside it"
grep -q folder-item "$work/repo/knowledge-base/data/backlog.json" || fail "the record was not written in the base folder"
[ ! -e "$work/repo/data" ] || fail "data was made at the repository root of a folder base"
# tad finds the same base by the same key (tad 0.8.0 and later)
(cd "$work/repo" && tad check >/dev/null) || fail "tad did not find the base from the repository root"
(cd "$work/repo/src" && tad q recent --format csv >/dev/null) || fail "tad did not find the base from a folder of the repository"

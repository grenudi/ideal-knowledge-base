#!/bin/sh
# A second source, followed by the pin: a source repository that names its pin file and marker in its `generic`
# list is laid into a base by bin/follow.sh as idealkb is - its files whole, the part of AGENTS.md between its
# marker lines, the pin file moved - the base's own files left; and a file two sources both list is found.
# Runs on scratch repositories; needs git. Ends 0 when every step says what it should, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-follow: $*"; exit 1; }
git="git -c user.name=t -c user.email=t@localhost"
src="$work/src"; mkdir -p "$src/queries" "$src/records"
cat > "$src/generic" <<'G'
#! pin = devicebase.toml
#! marker = template
# a second source: what a device base takes from it
queries/phone.sql
records/part.sql
AGENTS.md
G
echo "-- phone v1" > "$src/queries/phone.sql"; echo "-- part v1" > "$src/records/part.sql"
printf 'top\n<!-- template:begin -->\nthe template says v1\n<!-- template:end -->\nbottom\n' > "$src/AGENTS.md"
$git -C "$src" init -q; $git -C "$src" add -A; $git -C "$src" commit -qm v1; $git -C "$src" tag v0.1.0
echo "-- phone v2" > "$src/queries/phone.sql"; printf 'top\n<!-- template:begin -->\nthe template says v2\n<!-- template:end -->\nbottom\n' > "$src/AGENTS.md"
$git -C "$src" commit -qam v2; $git -C "$src" tag v0.2.0
base="$work/base"; mkdir -p "$base/queries" "$base/records"
printf 'own\n<!-- template:begin -->\nthe template says v1\n<!-- template:end -->\nmine\n' > "$base/AGENTS.md"
echo "-- the base's own part" > "$base/records/part.sql"
printf 'source = "x/src"\nversion = "0.1.0"\nown = ["records/part.sql"]\n' > "$base/devicebase.toml"
sh "$here/bin/follow.sh" --source "$src" "$base" 0.2.0 > "$work/said" || fail "follow ended $?: $(cat "$work/said")"
grep -q "phone v2" "$base/queries/phone.sql" || fail "the source's query was not laid"
grep -q "the template says v2" "$base/AGENTS.md" || fail "the marked part was not laid"
grep -q '^own$' "$base/AGENTS.md" && grep -q '^mine$' "$base/AGENTS.md" || fail "the base's own lines of AGENTS.md were not kept"
grep -q "phone v1\|part v2" "$base/records/part.sql" && fail "the base's own file was replaced"
grep -q '^version = "0.2.0"$' "$base/devicebase.toml" || fail "the pin did not move: $(cat "$base/devicebase.toml")"
grep -q '^source = "x/src"$' "$base/devicebase.toml" || fail "the pin lost its source"
[ ! -f "$base/idealkb.toml" ] || fail "a pin file the source did not name was made"
# one owner per file
other="$work/other"; mkdir -p "$other"; printf 'queries/phone.sql\nqueries/else.sql\n' > "$other/generic"
if sh "$here/bin/check-one-owner.sh" "$src" "$other" > "$work/dup" 2>&1; then fail "a file listed by two sources was not found"; fi
grep -q "queries/phone.sql" "$work/dup" || fail "the double owner was not named: $(cat "$work/dup")"
sh "$here/bin/check-one-owner.sh" "$src" "$here" > /dev/null 2>&1 || fail "idealkb and the source share a file: $(sh "$here/bin/check-one-owner.sh" "$src" "$here" 2>&1)"
echo "test-follow: a second source is laid by its own pin and marker; its own files are kept; a double owner is found"
# a source that serves its slice from a folder: files read from there, laid at the base's root
src2="$work/src2"; mkdir -p "$src2/layer/queries" "$src2/layer/bin" "$src2/queries"
printf '#! pin = layer.toml\n#! from = layer/\nqueries/slice.sql\nbin/tool.sh\n' > "$src2/generic"
echo "-- slice v1" > "$src2/layer/queries/slice.sql"; echo "tool v1" > "$src2/layer/bin/tool.sh"
echo "-- the source's own, not in the slice" > "$src2/queries/slice.sql"
$git -C "$src2" init -q; $git -C "$src2" add -A; $git -C "$src2" commit -qm s1; $git -C "$src2" tag v1.0.0
base2="$work/base2"; mkdir -p "$base2"
sh "$here/bin/follow.sh" --source "$src2" "$base2" 1.0.0 > "$work/said2" || fail "following a folder slice ended $?: $(cat "$work/said2")"
grep -q "slice v1" "$base2/queries/slice.sql" || fail "the slice file was not laid at the base's root from the folder"
[ -f "$base2/bin/tool.sh" ] || fail "the second slice file was not laid"
[ ! -d "$base2/layer" ] || fail "the folder itself was laid"
grep -q '^version = "1.0.0"$' "$base2/layer.toml" || fail "the pin of the folder source did not move"
echo "-- slice v2" > "$src2/layer/queries/slice.sql"; $git -C "$src2" commit -qam s2; $git -C "$src2" tag v1.1.0
sh "$here/bin/follow.sh" --source "$src2" "$base2" 1.1.0 > /dev/null || fail "the second release was not followed"
grep -q "slice v2" "$base2/queries/slice.sql" || fail "the second release's slice file was not laid"
# the same files from the slice and from another source are one file for the owner check
third="$work/third"; mkdir -p "$third"; printf 'queries/slice.sql\n' > "$third/generic"
if sh "$here/bin/check-one-owner.sh" "$src2" "$third" > /dev/null 2>&1; then fail "a slice file another source lists was not found"; fi
echo "test-follow: a folder slice is laid at the root by its own pin"
# a release that changed none of the slice's files is no reason to move a pin
echo "unrelated" > "$src2/README"; $git -C "$src2" add -A; $git -C "$src2" commit -qm unrelated; $git -C "$src2" tag v1.2.0
if sh "$here/bin/slice-changed.sh" "$src2" 1.1.0 1.2.0 > /dev/null; then fail "a release that changed no slice file was said to change the slice"; fi
sh "$here/bin/slice-changed.sh" "$src2" 1.0.0 1.1.0 > /dev/null || fail "a release that changed a slice file was said not to"
sh "$here/bin/slice-changed.sh" "$src" 0.1.0 0.2.0 > /dev/null || fail "a changed marked part was said not to change the slice"
echo "test-follow: a release that changed no file of the slice leaves the pin"
# a base in a folder: idealkb.toml at the repository root says where (base = "knowledge-base"); the files are laid there
# and the pin stays at the root; a base naming a folder outside the repository, or one that is not there, is refused
printf 'test-follow: a base in a folder is laid in that folder, its pin at the root\n'
fsrc="$work/fsrc"; mkdir -p "$fsrc/queries" "$fsrc/bin"
printf '# generic\nqueries/a.sql\nbin/install-ikb.sh\n' > "$fsrc/generic"; echo "-- a v1" > "$fsrc/queries/a.sql"
echo "# ikb v1" > "$fsrc/bin/install-ikb.sh"
$git -C "$fsrc" init -q; $git -C "$fsrc" add -A; $git -C "$fsrc" commit -qm v1; $git -C "$fsrc" tag v0.1.0
froot="$work/froot"; mkdir -p "$froot/knowledge-base"
printf 'source = "x/fsrc"\nversion = "0.0.1"\nown = []\n' > "$froot/idealkb.toml"; printf 'base = "knowledge-base"\n' > "$froot/tad.toml"
sh "$here/bin/follow.sh" --source "$fsrc" "$froot" 0.1.0 > "$work/said" || fail "follow of a folder base ended $?: $(cat "$work/said")"
[ -f "$froot/knowledge-base/queries/a.sql" ] || fail "the file was not laid in the base folder"
[ ! -e "$froot/queries" ] || fail "a file was laid at the repository root of a folder base"
[ -f "$froot/bin/install-ikb.sh" ] && [ ! -e "$froot/knowledge-base/bin/install-ikb.sh" ] || fail "the install script was not laid at the repository root, or was laid in the base folder"
grep -q '^version = "0.1.0"$' "$froot/idealkb.toml" || fail "the pin at the root did not move"
[ "$(sh "$here/bin/base-dir.sh" "$froot")" = "$froot/knowledge-base" ] || fail "base-dir.sh does not name the folder"
[ "$(sh "$here/bin/base-dir.sh" "$base")" = "$base" ] || fail "a root base is not its own folder"
printf 'base = "../out"\n' > "$froot/tad.toml"
if sh "$here/bin/base-dir.sh" "$froot" >/dev/null 2>&1; then fail "a base folder outside the repository was taken"; fi
printf 'base = "nothere"\n' > "$froot/tad.toml"
if sh "$here/bin/base-dir.sh" "$froot" >/dev/null 2>&1; then fail "a base folder that is not there was taken"; fi
# idealkb.toml of a GitHub source names the schema of the release it names, on its first line only; another pin
# file (the second source's layer.toml) or a source off GitHub has none
printf 'base = "knowledge-base"\n' > "$froot/tad.toml"
$git -C "$fsrc" remote add origin https://github.com/own/slice.git
sh "$here/bin/follow.sh" --source "$fsrc" "$froot" 0.1.0 > /dev/null || fail "following with an origin failed"
[ "$(head -1 "$froot/idealkb.toml")" = "#:schema https://raw.githubusercontent.com/own/slice/v0.1.0/schema/idealkb.schema.json" ] || fail "idealkb.toml does not name its schema: $(head -1 "$froot/idealkb.toml")"
[ "$(grep -c '^#:schema ' "$froot/idealkb.toml")" = 1 ] || fail "the schema line is not one"
$git -C "$src2" remote add origin https://github.com/own/slice.git
sh "$here/bin/follow.sh" --source "$src2" "$base2" 1.1.0 > /dev/null || fail "following with an origin failed"
[ "$(grep -c '^#:schema ' "$base2/layer.toml")" = 0 ] || fail "a schema line was written for another pin file"
fresh="$work/fresh"; mkdir -p "$fresh/knowledge-base"; printf 'source = "x/fsrc"\nversion = "0.0.1"\nown = []\n' > "$fresh/idealkb.toml"; printf 'base = "knowledge-base"\n' > "$fresh/tad.toml"
$git -C "$fsrc" remote set-url origin https://example.org/own/slice.git
sh "$here/bin/follow.sh" --source "$fsrc" "$fresh" 0.1.0 > /dev/null || fail "following a source off GitHub failed"
[ "$(grep -c '^#:schema ' "$fresh/idealkb.toml")" = 0 ] || fail "a schema line was written for a source off GitHub"
# a file a release no longer carries: `#! remove = FILE` in generic deletes it from the base, said once, then nothing
printf 'test-follow: a removed file is deleted from the base, said once\n'
rsrc="$work/rsrc"; mkdir -p "$rsrc/queries"
printf '# generic\nqueries/a.sql\n#! remove = bin/old.sh\n' > "$rsrc/generic"; echo "-- a v1" > "$rsrc/queries/a.sql"
$git -C "$rsrc" init -q; $git -C "$rsrc" add -A; $git -C "$rsrc" commit -qm v1; $git -C "$rsrc" tag v0.1.0
rbase="$work/rbase"; mkdir -p "$rbase/bin"; echo old > "$rbase/bin/old.sh"
printf 'source = "x/rsrc"\nversion = "0.0.1"\nown = []\n' > "$rbase/idealkb.toml"
sh "$here/bin/follow.sh" --source "$rsrc" "$rbase" 0.1.0 > "$work/said" || fail "follow with a remove ended $?: $(cat "$work/said")"
[ ! -e "$rbase/bin/old.sh" ] || fail "the removed file is still there"
grep -q 'bin/old.sh: removed' "$work/said" || fail "the removal was not said"
sh "$here/bin/follow.sh" --source "$rsrc" "$rbase" 0.1.0 > "$work/said" || fail "second follow ended $?"
! grep -q 'removed' "$work/said" || fail "a removal was said twice"
# a path that climbs out of the repository, or is absolute, is refused - in the list and in a removal - and nothing is laid
for bad in '../outside.sh' 'a/../../outside.sh' '/etc/outside.sh' '#! remove = ../outside.sh' '#! remove = # x ../out/file' '#! remove = fine.sh ../out/file'; do
	csrc="$work/csrc"; rm -rf "$csrc"; mkdir -p "$csrc"
	printf 'queries/q.sql\n%s\n' "$bad" > "$csrc/generic"; echo q > "$csrc"/q.sql
	$git -C "$csrc" init -q; $git -C "$csrc" add -A; $git -C "$csrc" commit -qm v1; $git -C "$csrc" tag v0.1.0
	cbase="$work/cbase"; rm -rf "$cbase"; mkdir -p "$cbase"; printf 'source = "x/csrc"\nversion = "0.0.1"\nown = []\n' > "$cbase/idealkb.toml"
	rc=0; sh "$here/bin/follow.sh" --source "$csrc" "$cbase" 0.1.0 > "$work/said" 2>&1 || rc=$?
	[ "$rc" = 2 ] || fail "'$bad' was not refused (ended $rc)"
	[ ! -e "$cbase/queries/q.sql" ] || fail "'$bad' was refused after files were laid"
done
# a last remove line with no newline is checked too, and a removal is never a pattern: nothing outside is deleted
for bad in '#! remove = ../out/file' '#! remove = .*/out/file'; do
	csrc="$work/csrc"; rm -rf "$csrc" "$work/cbase"; mkdir -p "$csrc" "$work/cbase/out" "$work/cbase/sub"; echo keep > "$work/cbase/out/file"
	printf 'q.sql\n%s' "$bad" > "$csrc/generic"; echo q > "$csrc/q.sql"
	$git -C "$csrc" init -q; $git -C "$csrc" add -A; $git -C "$csrc" commit -qm v1; $git -C "$csrc" tag v0.1.0
	cbase="$work/cbase/sub"; printf 'source = "x/csrc"\nversion = "0.0.1"\nown = []\n' > "$cbase/idealkb.toml"
	sh "$here/bin/follow.sh" --source "$csrc" "$cbase" 0.1.0 > "$work/said" 2>&1 || true
	[ -e "$work/cbase/out/file" ] || fail "'$bad' deleted a file outside the base"
done
# the pin name, a path into .git and a symlink the follower already has are refused too, and nothing is written outside
for case in 'pin=../p.toml' 'pin=/tmp/p.toml' 'list=.git/config' 'link=file' 'link=dir'; do
	csrc="$work/csrc"; rm -rf "$csrc" "$work/cbase"; mkdir -p "$csrc/queries" "$work/cbase/sub" "$work/cbase/outside"; echo keep > "$work/cbase/outside/q.sql"
	cbase="$work/cbase/sub"; printf 'source = "x/csrc"\nversion = "0.0.1"\nown = []\n' > "$cbase/idealkb.toml"; echo q > "$csrc/queries/q.sql"
	case $case in
	pin=*) printf '#! pin = %s\nqueries/q.sql\n' "${case#pin=}" > "$csrc/generic" ;;
	list=*) printf 'queries/q.sql\n%s\n' "${case#list=}" > "$csrc/generic" ;;
	link=file) printf 'queries/q.sql\n' > "$csrc/generic"; mkdir -p "$cbase/queries"; ln -s "$work/cbase/outside/q.sql" "$cbase/queries/q.sql" ;;
	link=dir) printf 'queries/q.sql\n' > "$csrc/generic"; ln -s "$work/cbase/outside" "$cbase/queries" ;;
	esac
	$git -C "$csrc" init -q; $git -C "$csrc" add -A; $git -C "$csrc" commit -qm v1; $git -C "$csrc" tag v0.1.0
	rc=0; sh "$here/bin/follow.sh" --source "$csrc" "$cbase" 0.1.0 > "$work/said" 2>&1 || rc=$?
	[ "$rc" = 2 ] || fail "'$case' was not refused (ended $rc): $(tail -n 2 "$work/said")"
	[ "$(cat "$work/cbase/outside/q.sql")" = keep ] || fail "'$case' wrote outside the base"
	[ ! -e "$work/p.toml" ] && [ ! -e /tmp/p.toml ] || fail "'$case' wrote its pin outside"
done

#!/bin/sh
# Brings every base that follows a source to that source's latest release. A source is a repository with a `generic`
# list, releases (tags vX) and a `consumers` list: ideal-knowledge-base itself and each repository named in ./sources.
# The base's pin file (the source's `#! pin =`, idealkb.toml by default) says which release it is at; bin/follow.sh lays
# the files and moves the pin, the five generic queries are asked of the base's data, and the change lands through land -
# so each base's own CI decides. Where the base had changed a followed file, the branch is pushed and a pull request
# opened but not landed: its diff is the signal to send that change upstream, or to name the file as the base's own.
# A file two sources list is refused first (bin/check-one-owner.sh). Run hourly by the lab machine; sources in order,
# ideal-knowledge-base first.
#   update-pins.sh now [OWNER/REPO...]    (default: the consumers of every source; with names: only those bases)
set -eu
[ "${1:-}" = now ] || { echo "usage: update-pins.sh now [OWNER/REPO...]" >&2; exit 2; }
shift
here=$(cd "$(dirname "$0")/.." && pwd)
git -C "$here" fetch -q --tags origin
only="$*"
failed=0; refused=""
# each base is followed in a worktree of its own, never in the clone the sessions working there share: a base
# that refuses a release leaves nothing behind but that worktree, removed after it
scratch=$(mktemp -d); trap 'rm -rf "$scratch"' EXIT
sources_dirs() { echo "$here"; grep -vE '^[[:space:]]*(#|$)' "$here/sources" 2>/dev/null | while read -r s; do echo "$HOME/Projects/$s"; done; }
latest_of() { # latest release of the source clone in $1: its tag without the v
	repo=$(git -C "$1" remote get-url origin | sed 's/\.git$//; s|.*[:/]\([^:/]*/[^:/]*\)$|\1|')
	gh release list -R "$repo" --limit 20 --exclude-drafts --json tagName -q '[.[].tagName | select(startswith("v"))] | first' | sed 's/^v//'
}
follow_one() { # follow_one SOURCE_DIR SOURCE_NAME LATEST PINNAME BASE
	src=$1; sname=$2; latest=$3; pinname=$4; r=$5
	dir="$HOME/Projects/$r"
	[ -d "$dir" ] || { echo "$r: not cloned at $dir" >&2; return 1; }
	git -C "$dir" fetch -q origin || { echo "$r: could not fetch" >&2; return 1; }
	pin=$(git -C "$dir" show "origin/main:$pinname" 2>/dev/null | sed -n 's/^version = "\(.*\)"$/\1/p')
	if [ "$pin" = "$latest" ]; then echo "$r: $sname $pin, current"; return 0; fi
	sc=0; [ -z "$pin" ] || sh "$here/bin/slice-changed.sh" "$src" "$pin" "$latest" || sc=$?
	if [ "$sc" = 1 ]; then echo "$r: $sname $latest changed no file of what it lays; the pin stays at $pin"; return 0; fi
	wt="$scratch/$(echo "$r" | tr / -)-$sname"
	git -C "$dir" worktree add -q -f -B "build/$sname-$latest" "$wt" origin/main || { echo "$r: no worktree" >&2; return 1; }
	cd "$wt"
	said=$(mktemp); own=0
	rc=0; "$here/bin/follow.sh" --source "$src" "$wt" "$latest" > "$said" || rc=$?
	case $rc in 0) ;; 3) own=1 ;; *) cat "$said" >&2; return 1 ;; esac
	basedir=$(sh "$here/bin/base-dir.sh" "$wt") || return 1
	cd "$basedir"
	asked=1
	for q in "about" "next" "find --text a" "row --id a" "recent"; do
		# shellcheck disable=SC2086 # each line is a query and its parameters, split on purpose
		tad q $q --format csv >/dev/null 2>&1 || { echo "$r: tad q $q does not answer on this base" >&2; asked=0; }
	done
	[ "$asked" = 1 ] || { echo "$r: $sname $latest not laid - the base needs what the release asks of its own tables first" >&2; return 1; }
	chk=$(tad check 2>&1) || { echo "$r: $sname $latest not laid - tad check on the laid base says: $(echo "$chk" | grep -m1 . | cut -c1-200); a base keeping its own tables.toml adds what the release declares" >&2; return 1; }
	if ! sh "$here/bin/check-own.sh" "$wt" >> "$said" 2>&1; then own=1; fi
	tad canon >/dev/null
	# the composed pages are what their queries write now that the release may have changed a query
	if grep -q '^\[tables.composed_pages\]' tables.toml 2>/dev/null; then
		ikb compose >/dev/null 2>&1 || echo "$r: ikb compose did not run - its composed pages may be stale" >> "$said"
	fi
	# a base's scripts, Makefile and workflows call only verbs its pinned tad has: a tad that dropped one (render) left
	# callers that fail quietly or check nothing; the round says which and refuses, the base mends it first
	if [ -f "$wt/bin/install-tad.sh" ]; then
		bt="$scratch/tad-$(basename "$r")"; mkdir -p "$bt"
		if ! ikb help tad-verbs >/dev/null 2>&1; then echo "$r: the ikb on this machine has no tad-verbs (install ikb 0.15 or later) - the base was not checked for tad verbs" >> "$said"
		elif TAD_DEST="$bt" sh "$wt/bin/install-tad.sh" >/dev/null 2>&1; then
			if ! verbs=$(PATH="$bt:$PATH" ikb tad-verbs "$wt" 2>&1); then
				echo "$verbs" >&2; echo "$r: $sname $latest not laid - the base calls a tad verb its pinned tad does not have" >&2; return 1
			fi
		fi
	fi
	# a base that commits its rendered pages under its own `make render` and its own pinned tad gets them re-rendered
	# (its Makefile is at the repository root or in the base's folder)
	mk=""; for d in "$wt" "$basedir"; do [ -z "$mk" ] && [ -f "$d/Makefile" ] && grep -q '^render:' "$d/Makefile" && mk=$d; done
	if [ -n "$mk" ] && [ -f "$wt/bin/install-tad.sh" ]; then
		bt="$scratch/tad-$(basename "$r")"; mkdir -p "$bt"
		if TAD_DEST="$bt" sh "$wt/bin/install-tad.sh" >/dev/null 2>&1 && PATH="$bt:$PATH" tad engine >/dev/null 2>&1 &&
			PATH="$bt:$PATH" make -s -C "$mk" canon render >/dev/null 2>&1; then :; else echo "$r: its own make render did not run - its pages may be stale" >> "$said"; fi
	fi
	# a base that keeps glimpses (oco.toml names its glimpses file) lands only a change that carries one
	glimpse=""
	if grep -q '^glimpses = ' "$wt/oco.toml" 2>/dev/null && command -v ocoeco >/dev/null 2>&1; then
		glimpse=$(ocoeco glimpse --dir "$wt" --kind build --by "idealkb update-pins" "$sname $latest: the pin moved" | sed -n 's#^added glimpses/##p')
		tad canon >/dev/null
	fi
	git add -A
	# the files this pin takes lines or the whole file out of, named in the commit as land asks: exactly the followed
	# files (the release's generic list, its removals and its pin file) that the staged change modifies or deletes -
	# computed from the change, never from what land complained about; a refusal on any other file stays a refusal
	takes=$(sh "$here/bin/pin-takes-out.sh" "$src" "$latest" "$pinname")
	git -c user.name="${GIT_NAME:-idealkb update-pins}" -c user.email="${GIT_EMAIL:-agent@creation-guidelines}" \
		commit -qm "build: $sname $latest" -m "The pin moves from ${pin:-none} to $latest; the files as that release has them:" -m "$(cat "$said")" ${takes:+-m "$takes"} ${glimpse:+-m "Glimpse: $glimpse"}
	# this round replaces the older ones of the base: they are closed, naming it
	sh "$here/bin/close-older-rounds.sh" "$r" "$sname" "$latest" >&2 || true
	if [ "$own" = 1 ]; then
		# the base's own change to a followed file goes up to the source as a pull request there, as the base had it
		for f in $(sed -n 's/^\(.*\): the base \(changed its generic part\|had its own version\) .*$/\1/p' "$said" | sort -u); do
			mkdir -p "$scratch/up"; rm -rf "$scratch/up/"*; mkdir -p "$scratch/up/$(dirname "$f")"
			git show "origin/main:$f" > "$scratch/up/$f" 2>/dev/null || continue
			sh "$here/bin/send-up.sh" "$src" "$scratch/up" "$(basename "$r")" "${pin:-0}" "$f" >> "$said" 2>&1 || true
		done
		git push -q -f origin "build/$sname-$latest"
		gh pr create -R "$r" --head "build/$sname-$latest" --title "build: $sname $latest - this base changed a followed file" \
			--body "$(printf 'This base had its own change to a file of %s. The diff shows it as the release has it; nothing was landed.\n\nSend the change upstream, or name the file in own in %s, then land this.\n\n%s\n' "$sname" "$pinname" "$(head -c 40000 "$said" | sed 's/^/    /')$(if [ "$(wc -c < "$said")" -gt 40000 ]; then printf '\n(cut at 40000 bytes: the commit has it whole)'; fi)")" >/dev/null
		echo "$r: $sname $latest laid, but this base changed a followed file - left as a pull request"
	else
		# a check GitHub leaves running holds land for hours: the round bounds each base and says which one it stopped on
		rc=0; AGENT_NAME="${AGENT_NAME:-ikb-pin-job.$(date +%Y%m%dT%H%M)}" timeout "${PINS_LAND_SECONDS:-1500}" land --no-manual > "$said.land" 2>&1 || rc=$?
		case $rc in
		0) echo "$r: $sname ${pin:-none} -> $latest, landed" ;;
		124) echo "$r: $sname $latest did not land within ${PINS_LAND_SECONDS:-1500} s (a check still running?); left on build/$sname-$latest, the round goes on" >&2; return 1 ;;
		*) echo "$r: $sname $latest refused by its checks ($(tail -n 1 "$said.land" | cut -c1-200)); left on build/$sname-$latest" >&2; return 1 ;;
		esac
	fi
	rm -f "$said" "$said.land"
}
# What the rounds remember: per base, the release it last refused and how many rounds running. A base that refuses the
# same release PINS_FILE_AFTER rounds (default 3) becomes one open item (bin/file-pin-failure.sh), once; a round that
# takes the base - or is current - forgets it.
state=${PINS_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/idealkb-update-pins}
note_round() { # note_round BASE RELEASE RC REASON
	f="$state/$(echo "$1" | tr / -)"
	if [ "$3" = 0 ]; then rm -f "$f"; return 0; fi
	mkdir -p "$state"
	n=1; [ "$(sed -n 1p "$f" 2>/dev/null)" = "$2" ] && n=$(( $(sed -n 2p "$f") + 1 ))
	printf '%s\n%s\n%s\n' "$2" "$n" "$(sed -n 3p "$f" 2>/dev/null)" > "$f"
	if [ "$n" -ge "${PINS_FILE_AFTER:-3}" ] && [ -z "$(sed -n 3p "$f")" ]; then
		if sh "$here/bin/file-pin-failure.sh" "$1" "$2" "$n" "$4" >&2; then printf '%s\n%s\nfiled\n' "$2" "$n" > "$f"; fi
	fi
}
# every source at its latest release, extracted, to check that no file has two sources
owners="$scratch/owners"; mkdir -p "$owners"; n=0; list=""
for src in $(sources_dirs); do
	[ -d "$src/.git" ] || [ -f "$src/.git" ] || { echo "update-pins: source $src is not cloned" >&2; failed=1; continue; }
	git -C "$src" fetch -q --tags origin 2>/dev/null || true
	latest=$(latest_of "$src"); [ -n "$latest" ] || continue
	n=$((n + 1)); mkdir -p "$owners/$n"; git -C "$src" archive "v$latest" | tar -x -C "$owners/$n"; list="$list $owners/$n"
done
# shellcheck disable=SC2086
if [ "$n" -ge 2 ] && ! sh "$here/bin/check-one-owner.sh" $list > "$scratch/dup" 2>&1; then
	cat "$scratch/dup" >&2; echo "update-pins: a file has two sources; nothing followed until one gives it up" >&2; exit 1
fi
for src in $(sources_dirs); do
	[ -d "$src" ] || continue
	git -C "$src" fetch -q origin 2>/dev/null || true
	latest=$(latest_of "$src")
	[ -n "$latest" ] || { echo "update-pins: no release of $src" >&2; continue; }
	sname=$(basename "$(git -C "$src" remote get-url origin | sed 's/\.git$//')")
	pinname=$(git -C "$src" show "v$latest:generic" 2>/dev/null | sed -n 's/^#! pin = \(.*\)$/\1/p' | head -1); : "${pinname:=idealkb.toml}"
	repos="$only"; [ -n "$repos" ] || repos=$(git -C "$src" show origin/main:consumers 2>/dev/null | grep -vE '^[[:space:]]*(#|$)' || true)
	for r in $repos; do
		# a base named on the command line is followed for every source it pins
		if [ -n "$only" ] && ! git -C "$HOME/Projects/$r" show "origin/main:$pinname" >/dev/null 2>&1; then continue; fi
		rc=0; follow_one "$src" "$sname" "$latest" "$pinname" "$r" 2> "$scratch/err" || rc=$?
		# said by the shell itself: a line a child process (cat) writes to a service's stderr can be lost in the journal
		if [ -s "$scratch/err" ]; then printf '%s\n' "$(cat "$scratch/err")" >&2; fi
		if [ "$rc" != 0 ]; then failed=1; refused="$refused $r"; fi
		note_round "$r" "$latest" "$rc" "$(tail -n 2 "$scratch/err" | tr '\n' ' ')"
		cd "$here"
		git -C "$HOME/Projects/$r" worktree remove --force "$scratch/$(echo "$r" | tr / -)-$sname" 2>/dev/null || true
	done
done
[ "$failed" = 0 ] || echo "update-pins: refused:$refused" >&2
exit $failed

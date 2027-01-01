#!/bin/sh
# An agent's name is made where its purpose's record is: an id made without a date is at most 24 characters, cut
# between words, and said on a line `name ID`; `ikb name --role R --purpose ID` prints ABBR--ROLE--PURPOSE, the
# abbreviation made of initials, a thing's own `abbr` kept whole. Run with the ikb of this tree (a release before
# this one has no `name`). Needs ikb and tad on the path.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
fail() { echo "test-names: $*"; exit 1; }
printf 'test-names: a purpose is named by its id, and an agent by role and purpose\n'
out=$(ikb backlog --title "Ikb makes purpose names for agents and sessions" --needs build --skip-render)
printf '%s\n' "$out" | grep -q '^name ikb-makes-purpose-names$' || fail "a made undated id is not cut at 24, or not said as a name: $out"
out=$(ikb decision --brief "A decision keeps its date and its length" --decision "yes" --why "test" --rejected "no" --about ikb-makes-purpose-names --skip-render)
printf '%s\n' "$out" | grep -q '^name ' && fail "a dated id was said as a name: $out"
printf '%s\n' "$out" | grep -q 'recorded decision 20[0-9][0-9]-' || fail "the decision was not recorded: $out"
out=$(ikb name --role builder --domain one-research --purpose ikb-makes-purpose-names) || fail "ikb name refused a name"
[ "$out" = "b-or-impn--builder--one-research--ikb-makes-purpose-names" ] || fail "initials, one part per name part: $out"
ikb thing --title "ideal-knowledge-base" --id ideal-knowledge-base --kind place --abbr ikb --skip-render >/dev/null
tad q abbr --format csv | grep -q 'ideal-knowledge-base,ikb' || fail "tad q abbr does not say the abbreviation"
out=$(ikb name --role builder --domain ideal-knowledge-base --purpose owner)
[ "$out" = "b-ikb-o--builder--ideal-knowledge-base--owner" ] || fail "an abbreviation in use is not kept: $out"
out=$(ikb name --role lane-coordinator --domain walleye --purpose fix-ideal-knowledge-base)
[ "$out" = "lc-w-fikb--lane-coordinator--walleye--fix-ideal-knowledge-base" ] || fail "a known run inside a purpose: $out"
# the domain is this repository when not given
git init -q . && git remote add origin https://github.com/grenudi/ideal-knowledge-base.git
out=$(ikb name --role builder --purpose owner)
[ "$out" = "b-ikb-o--builder--ideal-knowledge-base--owner" ] || fail "the repository is not the domain: $out"
if ikb name --role builder --domain d --purpose "this-purpose-name-is-much-longer-than-24" >/dev/null 2>&1; then fail "a purpose over 24 characters was named"; fi
if ikb name --role Builder --domain d --purpose x >/dev/null 2>&1; then fail "a role with capitals was taken"; fi
if ikb name --role builder --domain d >/dev/null 2>&1; then fail "a name without a purpose was made"; fi
echo "test-names: ok"

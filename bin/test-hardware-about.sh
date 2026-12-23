#!/bin/sh
# What a hardware row's about may name is the base's to say, as for every other about (tables.toml's marked part:
# "the base says what about may name in its own [[rules.references]]"): this tree, as a release, is followed into a
# fresh base; the base names a table of its own, parts, in its rule for hardware.about, and a hardware row about a
# part is kept and checks. tad asks every rule of a field together, so a rule in the marked part would narrow the
# base's (surya-lab: `ikb hardware --about audio-speaker` refused, "names nothing in backlog"). Runs on scratch
# copies; needs git, tad and ikb. Ends 0 when it holds, 1 at the first not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fail() { echo "test-hardware-about: $*"; exit 1; }
git="git -c user.name=t -c user.email=t@localhost"
src="$work/src"; mkdir -p "$src"
(cd "$here" && git ls-files -co --exclude-standard -z | xargs -0 cp --parents -t "$src")
$git -C "$src" init -q; $git -C "$src" add -A; $git -C "$src" commit -qm release; $git -C "$src" tag v9.9.9
base="$work/base"; mkdir -p "$base"
(cd "$base" && tad init . > /dev/null) || fail "tad init made no base"
sh "$here/bin/follow.sh" --source "$src" "$base" 9.9.9 > "$work/said" || fail "follow ended $?: $(cat "$work/said")"
cat >> "$base/tables.toml" <<'EOF'

[tables.parts]
key = ["id"]

[[tables.parts.fields]]
name = "id"
type = "string"
required = true

[[rules.references]]
field = "hardware.about"
to = ["backlog", "parts"]
EOF
cd "$base"
said=$(tad set parts --key audio-speaker 2>&1) || fail "the base's own part was not kept: $said"
said=$(ikb hardware --id speaker-probe --kind tool --name "a probe" --about audio-speaker 2>&1) ||
	fail "a hardware row about the base's part was refused: $said"
said=$(tad check 2>&1) || fail "tad check refused the base: $said"
said=$(ikb hardware --id nowhere-probe --kind tool --name "a probe" --about no-such-part 2>&1) &&
	fail "a hardware row about nothing the base names was kept: $said"
case $said in
*"about 'no-such-part' names nothing in"*) ;;
*) fail "a hardware row about nothing the base names was refused for another reason: $said" ;;
esac
echo "test-hardware-about: a base says what a hardware row's about may name; its rule is not narrowed"

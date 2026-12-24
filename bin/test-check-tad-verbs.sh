#!/bin/sh
# A caller of a verb tad does not have is named; a known verb, a comment and prose are not. Ends 0 when it holds.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
fail() { echo "test-check-tad-verbs: $*"; exit 1; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
cd "$w" && git init -q && mkdir -p bin .github/workflows
printf 'verify:\n\ttad canon && tad render; \\\n\t$(TAD) check\n# tad frobnicate in a comment\n' > Makefile
printf '\t@$(TAD) render\n' >> Makefile
printf 'tad q about\necho "tad is the engine"\nrun: tad statements\n' > bin/a.sh
printf '      - run: tad canon\n      - run: |\n          tad check\n          tad render\n' > .github/workflows/x.yml
git add -A
out=$(sh "$here/bin/check-tad-verbs.sh" 2>&1) && fail "unknown verbs were not refused"
echo "$out" | grep -q 'Makefile:2: tad render' || fail "Makefile render not named: $out"
echo "$out" | grep -q 'x.yml:4: tad render' || fail "workflow render not named: $out"
[ "$(echo "$out" | wc -l)" = 3 ] || fail "more than the two were named: $out"
echo "test-check-tad-verbs: ok"

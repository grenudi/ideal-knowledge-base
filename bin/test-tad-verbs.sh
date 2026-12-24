#!/bin/sh
# `ikb tad-verbs` names a call of a verb tad does not have where a command stands - a recipe, a run: block, a script -
# and never one in prose (a comment, a step's name, a string). Needs the ikb of this tree and tad on the path. Ends 0
# when it holds.
set -eu
fail() { echo "test-tad-verbs: $*"; exit 1; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
cd "$w" && git init -q && mkdir -p bin .github/workflows
printf '## tad draws no pages since 0.16\nverify:\n\ttad canon && tad render; \\\n\t$(TAD) check\n\t@$(TAD) draw\n\t# tad frobnicate in a comment\n' > Makefile
printf 'tad q about\necho "tad checks it"\ntad statements\n' > bin/a.sh
printf 'jobs:\n  v:\n    steps:\n      - name: reshapes the fetched data; tad checks it\n        run: tad canon\n      - run: |\n          tad check\n          tad render\n      - run: echo "${{ github.ref }}" && tad sql "select 1"\n' > .github/workflows/x.yml
git add -A
out=$(ikb tad-verbs "$w" 2>&1) && fail "unknown verbs were not refused"
echo "$out" | grep -q 'Makefile:3: tad render' || fail "recipe render not named: $out"
echo "$out" | grep -q 'Makefile:5: tad draw' || fail "make-var draw not named: $out"
echo "$out" | grep -q 'x.yml:7: tad render' || fail "workflow render not named: $out"
[ "$(echo "$out" | grep -c ' - the pinned tad has no')" = 3 ] || fail "not exactly the three named: $out"
echo "test-tad-verbs: ok"

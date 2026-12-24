#!/bin/sh
# A page `tad render` once wrote is removed unless a README names it; the dry run removes nothing. Ends 0 when it holds.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
fail() { echo "test-drop-rendered: $*"; exit 1; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
cd "$w" && git init -q && mkdir docs && printf '<!-- x -->\n# T\nGenerated from data/ by tad\n' > docs/a.md && cp docs/a.md docs/b.md && printf 'own words\n' > docs/hand.md
printf 'see [b](docs/b.md)\n' > README.md; git add -A; git -c user.name=t -c user.email=t@l commit -qm x
sh "$here/bin/drop-rendered.sh" --dry-run | grep -q 'docs/a.md: would be removed' || fail "dry run did not say a.md"
[ -f docs/a.md ] || fail "dry run removed a page"
out=$(sh "$here/bin/drop-rendered.sh")
[ ! -f docs/a.md ] || fail "an unnamed rendered page stayed"
[ -f docs/b.md ] && echo "$out" | grep -q 'docs/b.md: kept - named by README.md' || fail "a named page was removed or not said: $out"
[ -f docs/hand.md ] || fail "a hand-written page was removed"
# a docs/ served as a site is left alone
touch docs/_config.yml; git add -A; out=$(sh "$here/bin/drop-rendered.sh"); [ -f docs/b.md ] && echo "$out" | grep -q 'served as a site' || fail "a served docs/ was touched: $out"
echo "test-drop-rendered: ok"

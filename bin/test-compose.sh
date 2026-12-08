#!/bin/sh
# Composed pages are rows: `ikb composed-page` records one, `ikb compose` writes every page from the query its
# row names, `ikb compose --check` fails when a page is not what its query writes. Run with the ikb of this
# tree. Needs ikb and tad on the path.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
fail() { echo "test-compose: $*"; exit 1; }
printf 'test-compose: a page is its query, written and checked\n'
cat > queries/hello.sql <<'SQL'
-- A page for the test: one md row per line.
SELECT 'hello' AS md UNION ALL SELECT 'world' AS md;
SQL
cat > queries/greet.sql <<'SQL'
-- A page asked with --of
-- --of string = x
SELECT 'greet ' || $of AS md;
SQL
ikb composed-page --page docs/composed/hello.md --query hello --about decisions-test --brief "test page" --skip-render >/dev/null
ikb composed-page --page docs/composed/greetings/to-you.md --query greet --param you --about decisions-test --brief "asked page" --skip-render >/dev/null
tad canon >/dev/null
ikb compose --check >/dev/null 2>&1 && fail "a missing page passed the check"
ikb compose | grep -q '2 page' || fail "compose did not write two pages"
[ "$(cat docs/composed/hello.md)" = "$(printf 'hello\nworld')" ] || fail "page is not the md rows"
[ "$(cat docs/composed/greetings/to-you.md)" = "greet you" ] || fail "param was not asked with --of"
ikb compose --check | grep -q fresh || fail "fresh pages failed the check"
echo hand >> docs/composed/hello.md
ikb compose --check >/dev/null 2>&1 && fail "a hand-edited page passed the check"
ikb compose >/dev/null
ikb compose --check >/dev/null || fail "compose did not restore the page"
echo "test-compose: ok"

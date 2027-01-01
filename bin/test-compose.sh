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
# a page no row names stands and goes stale unseen: the check names it, compose takes it out and says so
printf 'old\n' > docs/composed/stray.md
said=$(ikb compose --check 2>&1) && fail "a page no row names passed the check"
printf '%s\n' "$said" | grep -q 'stray.md (no row names it)' || fail "the stray page was not named: $said"
ikb compose >/dev/null
[ ! -e docs/composed/stray.md ] || fail "compose left the page no row names"
ikb compose --check >/dev/null || fail "compose did not settle after taking the stray page out"
# a page need not be markdown: a row may name an .rst page in docs, written from the same md column
cat > queries/title.sql <<'SQL'
-- An rst page for the test: a title and its underline.
SELECT 'Title' || chr(10) || '=====' AS md;
SQL
ikb composed-page --page docs/title.rst --query title --about decisions-test --brief "rst page" --skip-render >/dev/null
tad canon >/dev/null
ikb compose --check >/dev/null 2>&1 && fail "a missing rst page passed the check"
ikb compose >/dev/null
[ "$(cat docs/title.rst)" = "$(printf 'Title\n=====')" ] || fail "rst page is not the md rows"
ikb compose --check | grep -q fresh || fail "a fresh rst page failed the check"
echo hand >> docs/title.rst
ikb compose --check >/dev/null 2>&1 && fail "a hand-edited rst page passed the check"
ikb compose >/dev/null
ikb compose --check >/dev/null || fail "compose did not restore the rst page"
# the page stood outside docs/composed and its row is taken out: the manifest still knows it, so it is named, then taken out
grep -v "docs/title.rst" data/composed_pages.json > data/cp.new; mv data/cp.new data/composed_pages.json  # a row gone by a merge or by hand (ikb remove would write the pages again itself)
said=$(ikb compose --check 2>&1) && fail "a page whose row was removed passed the check"
printf '%s\n' "$said" | grep -q 'docs/title.rst (no row names it)' || fail "the page outside docs/composed was not named: $said"
ikb compose >/dev/null
[ ! -e docs/title.rst ] || fail "compose left the page outside docs/composed whose row was removed"
ikb compose --check >/dev/null || fail "compose did not settle after taking the rst page out"
# a base whose tables.toml does not declare composed_pages (a bare tad init base, as one that keeps tables.toml as
# its own and so is never laid idealkb's part) is told so and what to do, not tad's catalog error
bare="$work/bare"; mkdir -p "$bare" && (cd "$bare" && tad init . >/dev/null)
said=$(cd "$bare" && ikb compose --check 2>&1) && fail "compose passed on a base without composed_pages"
printf '%s\n' "$said" | grep -q "declares no table composed_pages" || fail "compose did not name the missing table: $said"
printf '%s\n' "$said" | grep -q "Take tables.toml out of own" || fail "compose did not say what to do: $said"
echo "test-compose: ok"

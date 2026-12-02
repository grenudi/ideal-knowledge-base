#!/bin/sh
# bin/check-licences.sh on a scratch repository: a licence text (LICENSE, LICENSE-*, LICENSES/*) needs no
# annotation of its own, a file without a licence is refused, a licence named without its text is refused.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cd "$work"; git init -q
printf 'x\n' > a; printf 'MIT text\n' > LICENSE-MIT; printf 'Apache text\n' > LICENSE-APACHE; mkdir LICENSES; printf 'text\n' > LICENSES/X.txt
printf '[[annotations]]\npath = "a"\nSPDX-License-Identifier = "MIT OR Apache-2.0"\n' > REUSE.toml
git add -A
sh "$here/check-licences.sh" >/dev/null || { echo "licence texts were refused"; exit 1; }
printf 'y\n' > b; git add -A
if sh "$here/check-licences.sh" >/dev/null 2>&1; then echo "a file without a licence was taken"; exit 1; fi
git rm -q -f b; git rm -q -f LICENSE-APACHE
if sh "$here/check-licences.sh" >/dev/null 2>&1; then echo "a licence without its text was taken"; exit 1; fi
echo "test-licences: texts need no annotation; a missing licence or text is refused"

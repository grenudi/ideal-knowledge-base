#!/bin/sh
# Where the knowledge base of a repository is: the folder its root idealkb.toml names with `base = "FOLDER"`, the
# root itself when it names none. Prints that folder's absolute path. One rule for every tool that works on a base
# (follow.sh, update-pins.sh, followers-answer.sh, ikb, CI): a base at the root and a base in a folder are the same
# thing, found the same way.
#   base-dir.sh [ROOT]    (default: the current repository's root)
set -eu
root=$(cd "${1:-$(git rev-parse --show-toplevel)}" && pwd)
sub=$(sed -n 's/^base = "\(.*\)"$/\1/p' "$root/idealkb.toml" 2>/dev/null | head -1)
case "${sub:-.}" in /* | *..*) echo "base-dir: base = \"$sub\" must be a folder inside the repository" >&2; exit 2 ;; esac
dir="$root/${sub:-.}"
[ -d "$dir" ] || { echo "base-dir: the base folder $dir does not exist" >&2; exit 2; }
(cd "$dir" && pwd)

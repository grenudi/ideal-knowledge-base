#!/bin/sh
# A newer round replaces the older ones of the same base: every other open pull request from a branch
# build/SOURCE-VERSION is closed, naming the round that supersedes it, and its branch deleted. The base follows the
# latest release only, so an older round left open is a red pull request nobody should take.
#   close-older-rounds.sh BASE SOURCE VERSION        (BASE as OWNER/NAME; needs gh)
set -eu
[ $# -eq 3 ] || { echo "usage: close-older-rounds.sh BASE SOURCE VERSION" >&2; exit 2; }
base=$1; source=$2; version=$3
gh pr list -R "$base" --state open --json number,headRefName --jq ".[] | select(.headRefName | startswith(\"build/$source-\")) | select(.headRefName != \"build/$source-$version\") | .number" |
	while read -r n; do
		gh pr close "$n" -R "$base" --delete-branch --comment "Superseded by the round for $source $version: a base follows the latest release only." >/dev/null && echo "$base: closed round #$n, superseded by $source $version"
	done

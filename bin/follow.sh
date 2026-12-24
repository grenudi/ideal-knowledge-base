#!/bin/sh
# Brings a knowledge base to a release of ideal-knowledge-base: the files named in `generic`, as that release has them.
# The laying is rhizoid's (git-rhizoid/rhizoid, `rhizoid follow`), the one follower, pinned by version and sha256 in
# bin/install-rhizoid.sh; this is the entry the tools of this repository call, and says nothing of its own:
#   bin/follow.sh [--source DIR] BASE VERSION
# DIR is a clone of the source holding the tag vVERSION (default: this checkout). Ends as rhizoid follow does: 0 when the
# base had no change of its own to a generic file, 3 when it had, 2 on a refusal or a wrong call.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
[ "${1:-}" = --source ] || set -- --source "$here" "$@"
rhizoid=$(sh "$here/bin/install-rhizoid.sh") || exit 2
exec "$rhizoid" follow "$@"

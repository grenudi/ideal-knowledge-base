#!/bin/sh
# An older round is closed, the newest and every other pull request left alone; run with a stand-in gh that lists three
# pull requests and says each close. Ends 0 when it holds, 1 if not.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
fail() { echo "test-close-older-rounds: $*"; exit 1; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
cat > "$w/gh" <<'G'
#!/bin/sh
case $1 in
pr) case $2 in
	list) while [ $# -gt 0 ]; do [ "$1" = --jq ] && { jq -r "$2" "$FAKE"; break; }; shift; done ;;
	close) echo "$3" >> "$LOG" ;;
	esac ;;
esac
G
chmod +x "$w/gh"
echo '[{"number":1,"headRefName":"build/ideal-knowledge-base-0.46.2"},{"number":2,"headRefName":"build/ideal-knowledge-base-0.46.3"},{"number":3,"headRefName":"feat/other"}]' > "$w/fake.json"
FAKE=$w/fake.json LOG=$w/log PATH="$w:$PATH" sh "$here/bin/close-older-rounds.sh" o/b ideal-knowledge-base 0.46.3 > "$w/said"
[ "$(cat "$w/log")" = 1 ] || fail "closed: $(cat "$w/log" 2>/dev/null)"
grep -q 'closed round #1' "$w/said" || fail "not said"
echo "test-close-older-rounds: ok"

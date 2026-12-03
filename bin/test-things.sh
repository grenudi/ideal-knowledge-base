#!/bin/sh
# A thing and its answers to the eleven questions, as rows: ikb thing, ikb answer, tad q unanswered. On a scratch copy
# of this base: the kinds and questions are laid, a thing must have one of the kinds, an answer is words or a row
# (never both, never neither), a question answered in words refuses a row, an answer pointing at no row is refused,
# and the query lists exactly the questions left. Needs tad and ikb on the path.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -R "$here/tables.toml" "$here/data" "$here/queries" "$here/records" "$work/"
cd "$work"
ik() { ikb "$@" --skip-render >/dev/null; }
must_refuse() { if ikb "$@" --skip-render >/dev/null 2>&1; then echo "taken, must be refused: $*"; exit 1; fi; }
q() { tad q "$@" --format csv 2>&1; }
[ "$(q row --id thing-that-runs | grep -c .)" -ge 1 ] || { echo "the kinds are not laid"; exit 1; }
[ "$(jq -s length data/thing_questions.json)" = 11 ] || { echo "the eleven questions are not laid"; exit 1; }
printf 'test-things: a thing, its answers, and what is left\n'
export OCOECO_BY=test
ik thing --title "The hourly pin job" --kind thing-that-runs --level one
ik thing --title "Why it exists" --kind intent
must_refuse thing --title "x" --kind not-a-kind
must_refuse thing --title "x" --kind place --level sometimes
out=$(q unanswered --thing the-hourly-pin-job); n=$(printf '%s\n' "$out" | grep -c ',not known yet')
[ "$n" = 11 ] || { echo "a new thing leaves $n questions, not 11: $out"; exit 1; }
ik answer --thing the-hourly-pin-job --question q-which --says "idealkb-update-pins.service" --how read
ik answer --thing the-hourly-pin-job --question q-why --to why-it-exists --how declared
ik answer --thing the-hourly-pin-job --question q-until --says "not known yet"
out=$(q unanswered --thing the-hourly-pin-job)
[ "$(printf '%s\n' "$out" | grep -c ',not known yet')" = 8 ] || { echo "three answered must leave 8: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'q-which' && { echo "an answered question is listed: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'q-until' && { echo "not known yet counts as given: $out"; exit 1; }
q unanswered | grep -q 'the-hourly-pin-job.*3 of 11 answered' || { echo "the count is not shown: $(q unanswered)"; exit 1; }
must_refuse answer --thing no-thing --question q-which --says x
must_refuse answer --thing the-hourly-pin-job --question q-nothing --says x
must_refuse answer --thing the-hourly-pin-job --question q-where
must_refuse answer --thing the-hourly-pin-job --question q-where --says x --to why-it-exists
must_refuse answer --thing the-hourly-pin-job --question q-which --to why-it-exists
must_refuse answer --thing the-hourly-pin-job --question q-where --to no-such-row
must_refuse answer --thing the-hourly-pin-job --question q-where --says x --how guessed
ik answer --thing the-hourly-pin-job --question q-which --says "replaced" --how typed
[ "$(jq -s '[.[] | select(.question == "q-which")] | length' data/thing_answers.json)" = 1 ] || { echo "an answer was not replaced"; exit 1; }
echo "test-things: ok"

#!/usr/bin/env bash
# Waits until the verdict of the present round is saved, and prints its path. Uses no tokens. Exit code 8: there will be no verdict.
set -euo pipefail

DIR="${1:?Usage: $0 <context folder>}"
SKILL="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$(cd "$DIR" && pwd)"
BRIEF="$DIR/steps/verdict-brief.md"
RESULT="$DIR/step-results/verdict.md"

# The brief has the time of its start, so each start of verdict has another brief
brief=$(cat "$BRIEF" 2> /dev/null) || brief=""

finish_if_ready() {
	[ "$(cat "$BRIEF" 2> /dev/null)" = "$brief" ] || { echo "verdict was started again, and this wait was for the earlier start. The wait of the new start reports it" >&2; exit 8; }
	if [ -s "$RESULT" ] && [ "$RESULT" -nt "$BRIEF" ]; then
		echo "$RESULT"
		exit 0
	fi
}

while true; do
	[ -e "$BRIEF" ] || { echo "verdict was not started, or a new round moved its brief to $DIR/previous" >&2; exit 8; }
	finish_if_ready

	# Only agterm can say that the session is closed. A list that could not be read says nothing
	if [ "${AGTERM_ENABLED:-}" = 1 ] && open=$("$BASH" "$SKILL/scripts/open-sessions.sh" "$DIR" verdict 2> /dev/null) && [ -z "$open" ]; then
		# The verdict can be saved between the two checks
		finish_if_ready
		echo "The session of verdict was closed before it saved a verdict" >&2
		exit 8
	fi

	sleep 10
done

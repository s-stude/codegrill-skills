#!/usr/bin/env bash
# Waits until every started job has saved a complete result for the present commit. Uses no tokens.
set -euo pipefail

DIR="${1:?Usage: $0 <context folder>}"
SHA=$(sed -n 's/^- SHA: //p' "$DIR/context.md")
[ -n "$SHA" ] || { echo "$DIR/context.md has no SHA: collect the context again" >&2; exit 2; }
last=""
told=" "

# Prints why a result cannot be used yet, or nothing
problem() {
	local result="$DIR/step-results/$1.md"
	[ -s "$result" ] || { echo "no result"; return; }
	[ "$result" -nt "$DIR/steps/$1-brief.md" ] || { echo "result is from an earlier run"; return; }
	grep -qi "commit:.*${SHA:0:8}" "$result" || { echo "result does not name the commit ${SHA:0:8}"; return; }
}

# The job has finished, so this wait does not end until a person corrects the file
tell_wrong_commit() {
	local result="$DIR/step-results/$1.md"
	case "$told" in *" $1 "*) return ;; esac
	told="$told$1 "
	echo "$1 is saved, but it names another commit: $result"
	echo "  If it is about this change, correct its line to: Commit: $SHA"
	[ "${AGTERM_ENABLED:-}" = 1 ] || return 0
	agtermctl notify "The result of $1 names another commit. This session shows what to correct" \
		--title "$(basename "$DIR") verdict waits" --target "$AGTERM_SESSION_ID" --socket "$AGTERM_SOCKET" > /dev/null 2>&1 || true
}

while true; do
	waiting=""
	for brief in "$DIR"/steps/*-brief.md; do
		[ -e "$brief" ] || continue
		job="$(basename "$brief" -brief.md)"
		[ "$job" = verdict ] && continue
		why="$(problem "$job")"
		[ -z "$why" ] || waiting="$waiting $job ($why)"
		case "$why" in *"does not name the commit"*) tell_wrong_commit "$job" ;; esac
	done

	[ -n "$waiting" ] || { echo "All results are ready."; exit 0; }
	[ "$waiting" = "$last" ] || echo "$(date +%H:%M) Waiting for:$waiting. Press Enter to start without them."
	last="$waiting"

	if [ ! -t 0 ]; then
		sleep 10
	elif read -r -t 10; then
		echo "Started without:$waiting"
		exit 0
	fi
done

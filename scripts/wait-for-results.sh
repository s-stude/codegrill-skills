#!/usr/bin/env bash
# Waits until every started job has saved a complete result for the present commit. Uses no tokens.
set -euo pipefail

DIR="${1:?Usage: $0 <context folder>}"
SHA=$(sed -n 's/^- SHA: //p' "$DIR/context.md")
[ -n "$SHA" ] || { echo "$DIR/context.md has no SHA: collect the context again" >&2; exit 2; }
last=""

# Prints why a result cannot be used yet, or nothing
problem() {
	local result="$DIR/step-results/$1.md"
	[ -s "$result" ] || { echo "no result"; return; }
	[ "$result" -nt "$DIR/steps/$1-brief.md" ] || { echo "result is from an earlier run"; return; }
	grep -qi "commit:.*${SHA:0:8}" "$result" || { echo "result does not name the commit ${SHA:0:8}"; return; }
}

while true; do
	waiting=""
	for brief in "$DIR"/steps/*-brief.md; do
		[ -e "$brief" ] || continue
		job="$(basename "$brief" -brief.md)"
		[ "$job" = verdict ] && continue
		why="$(problem "$job")"
		[ -z "$why" ] || waiting="$waiting $job ($why)"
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

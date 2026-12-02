#!/usr/bin/env bash
# Waits until every started job has saved its result, so that the verdict job does not start too early. Uses no tokens.
set -euo pipefail

DIR="${1:?Usage: $0 <context folder>}"
last=""

while true; do
	waiting=""
	for brief in "$DIR"/steps/*-brief.md; do
		[ -e "$brief" ] || continue
		job="$(basename "$brief" -brief.md)"
		[ "$job" = verdict ] && continue
		# A result that is older than its brief is from an earlier run
		[ "$DIR/step-results/$job.md" -nt "$brief" ] || waiting="$waiting $job"
	done

	[ -n "$waiting" ] || { echo "All results are ready."; exit 0; }
	[ "$waiting" = "$last" ] || echo "$(date +%H:%M) Waiting for:$waiting. Press Enter to start without them."
	last="$waiting"

	if read -r -t 10; then echo "Started without:$waiting"; exit 0; fi
done

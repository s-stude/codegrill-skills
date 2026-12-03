#!/usr/bin/env bash
# Lists the runs of one subject, the newest first: "run-012", "run-011"...
set -euo pipefail

SUBJECT_DIR="${1:?Usage: $0 <subject folder>}"
[ -d "$SUBJECT_DIR" ] || exit 0
for run in "$SUBJECT_DIR"/run-*; do
	if [ -d "$run" ] && [[ "$(basename "$run")" =~ ^run-[0-9]+$ ]]; then basename "$run"; fi
done | sort -t- -k2,2nr

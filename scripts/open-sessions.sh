#!/usr/bin/env bash
# Lists the open companion sessions of one run: "<session id> <job> <status>". Also the finished ones, because they can still write their result.
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] || { echo "Usage: $0 <run folder> [job...]" >&2; exit 2; }
shift
[ "${AGTERM_ENABLED:-}" = 1 ] || exit 0

SKILL="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(git rev-parse --show-toplevel)"
# With the subject, because each subject has a run-001
NAME="$(basename "$(dirname "$DIR")") $(basename "$DIR")"
[ $# -gt 0 ] || set -- $(cd "$SKILL/prompts" && ls | sed 's/\.md$//')

windows=$(agtermctl window list --json --socket "$AGTERM_SOCKET" | jq -r '[.. | objects | select(.open? == true) | .id] | unique | .[]')
for window in $windows; do
	tree=$(agtermctl tree --json --socket "$AGTERM_SOCKET" --window "$window")
	for job in "$@"; do
		# The folder of the worktree too: another worktree can review a subject with the same name
		jq -r --arg name "$NAME $job" --arg root "$ROOT" --arg job "$job" \
			'.. | objects | select(.name? == $name and .cwd? == $root) | "\(.id) \($job) \(.status // "open")"' <<< "$tree"
	done
done

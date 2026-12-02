#!/usr/bin/env bash
# Writes the brief of one job, opens an agterm companion session where Claude reads the prompt and does it, and prints the session id.
set -euo pipefail

DIR="${1:-}"; JOB="${2:-}"; QUESTION="${3:-}"
SKILL="$(cd "$(dirname "$0")/.." && pwd)"

[ -n "$DIR" ] && [ -f "$DIR/context.md" ] && [ -f "$SKILL/prompts/$JOB.md" ] || {
	echo "Usage: $0 <context folder> <job> [user's question]" >&2
	echo "Jobs: $(cd "$SKILL/prompts" && ls | sed 's/\.md$//' | tr '\n' ' ')" >&2
	exit 2
}
ROOT="$(git rev-parse --show-toplevel)"
DIR="$(cd "$DIR" && pwd)"
mkdir -p "$DIR/steps" "$DIR/step-results"
if [ "$JOB" = synthesize ] && [ -z "$(find "$DIR/steps" "$DIR/step-results" -name '*.md' ! -name 'synthesize*')" ]; then
	echo "synthesize joins the results of other jobs: start at least one of them first" >&2
	exit 5
fi

cat > "$DIR/steps/$JOB-brief.md" <<BRIEF
# Brief: $JOB

1. Your prompt: $SKILL/prompts/$JOB.md
2. The rules for every job: $SKILL/rules.md
3. The context of the change: $DIR/context.md
4. Save your result here: $DIR/step-results/$JOB.md

The user's question, in their words: ${QUESTION:-none, the prompt has the question}
BRIEF

CLAUDE="$(type -P claude)" || { echo "claude is not on PATH" >&2; exit 4; }

# A job only reads: commands that can change an MR or push are refused whatever the permission mode is
DENY=("Bash(*git push*)")
for action in approve close create delete for merge note rebase reopen revoke subscribe todo unsubscribe update; do
	DENY+=("Bash(*glab mr $action*)")
done
for action in cancel delete retry run trigger; do
	DENY+=("Bash(*glab ci $action*)")
done
for flag in "-X" "--method" "-f" "--raw-field" "-F" "--field" "--input" "--form"; do
	DENY+=("Bash(*glab api* $flag*)")
done

# A script file, not an inline command: nested quotes in --command are easy to break
{
	printf '#!/bin/zsh -l\ncd %q || exit 1\n' "$ROOT"
	[ "$JOB" = synthesize ] && printf 'bash %q %q || exit 1\n' "$SKILL/scripts/wait-for-results.sh" "$DIR"
	printf 'exec %q %q --disallowedTools' "$CLAUDE" "Read $DIR/steps/$JOB-brief.md, then read the prompt it names and do that job."
	printf ' %q' "${DENY[@]}"
	echo
} > "$DIR/start-$JOB.sh"
chmod +x "$DIR/start-$JOB.sh"

[ "${AGTERM_ENABLED:-}" = 1 ] || { echo "Not inside agterm. Run this in another terminal: $DIR/start-$JOB.sh" >&2; exit 3; }

agtermctl session new --socket "$AGTERM_SOCKET" --parent "$AGTERM_SESSION_ID" --cwd "$ROOT" \
	--name "$(basename "$DIR") $JOB" --no-select --wait --command "$(printf %q "$DIR/start-$JOB.sh")"

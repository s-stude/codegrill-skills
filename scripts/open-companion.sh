#!/usr/bin/env bash
# Writes the brief of one job, opens an agterm companion session where Claude reads the prompt and does it, and prints the session id.
set -euo pipefail

DIR="${1:-}"; JOB="${2:-}"; QUESTION="${3:-}"
SKILL="$(cd "$(dirname "$0")/.." && pwd)"

[ -n "$DIR" ] && [ -f "$DIR/context.md" ] && [ -f "$DIR/snapshot-id.txt" ] && [ -f "$SKILL/prompts/$JOB.md" ] || {
	echo "Usage: $0 <run folder> <job> [user's question]" >&2
	echo "Jobs: $(cd "$SKILL/prompts" && ls | sed 's/\.md$//' | tr '\n' ' ')" >&2
	exit 2
}

CLAUDE="$(type -P claude)" || { echo "claude is not on PATH" >&2; exit 4; }
ROOT="$(git rev-parse --show-toplevel)"
DIR="$(cd "$DIR" && pwd)"
mkdir -p "$DIR/steps" "$DIR/step-results"

if [ "$JOB" = verdict ] && [ -z "$(find "$DIR/steps" "$DIR/step-results" -name '*.md' ! -name 'verdict*')" ]; then
	echo "The verdict job joins the results of other jobs: start at least one of them first" >&2
	exit 5
fi

NAME="$(basename "$DIR") $JOB"
# One open session for each job: an old one, also a finished one, can still write the same result file
old=$("$BASH" "$SKILL/scripts/open-sessions.sh" "$DIR" "$JOB")
if [ -n "$old" ]; then
	echo "\"$NAME\" has an open session. Ask the user if it can be closed, then close it and run this again:" >&2
	while read -r id _ status; do
		echo "  agtermctl session close --undoable --target $id    # $status, agterm://session/$id" >&2
	done <<< "$old"
	exit 6
fi

# The result of an earlier run is kept, but it must not look like the result of this one
if [ -e "$DIR/step-results/$JOB.md" ]; then
	mkdir -p "$DIR/previous"
	mv "$DIR/step-results/$JOB.md" "$DIR/previous/$JOB-$(date +%Y%m%d-%H%M%S).md"
fi

if [ "$JOB" = verdict ]; then
	# The started lenses, also those without a result: verdict must not take "never started" for "failed"
	started=""; left=""
	for prompt in "$SKILL"/prompts/*.md; do
		lens="$(basename "$prompt" .md)"
		[ "$lens" != verdict ] || continue
		if [ -e "$DIR/steps/$lens-brief.md" ]; then started="$started $lens"; else left="$left $lens"; fi
	done
	# The files keep their time when they are moved to previous/. A round without a verdict has no such file
	last=""
	for file in "$DIR"/previous/*/step-results/verdict.md "$DIR"/previous/verdict-*.md; do
		if [ -s "$file" ] && { [ -z "$last" ] || [ "$file" -nt "$last" ]; }; then last="$file"; fi
	done
	HEADER="
7. The scope of this review:

Lenses of this round:$started
Not run on this commit:${left:- none}

8. What was open before:

The last verdict: ${last:-none}

Started: $(date +%Y%m%d-%H%M%S)-$$
"
else
	# verdict waits for this line. The question can name another commit of the same change, such as its squash commit
	HEADER="
7. The first line after the title of your result. Copy it without changes, also if the question names another commit:

Commit: $(sed -n 's/^- SHA: //p' "$DIR/context.md")
"
fi

mkdir -p "$DIR/evidence/$JOB" "$DIR/work/$JOB"
cat > "$DIR/steps/$JOB-brief.md" <<BRIEF
# Brief: $JOB

1. Your prompt: $SKILL/prompts/$JOB.md
2. The rules for every job: $SKILL/rules.md
3. The context of the change: $DIR/context.md
4. Save your result here: $DIR/step-results/$JOB.md
5. Your evidence folder, for what the report links to: $DIR/evidence/$JOB
6. Your work folder, for all other files: $DIR/work/$JOB
$HEADER

The user's question, in their words: ${QUESTION:-none, the prompt has the question}
BRIEF

# An extra guard against the usual write commands, not a full lock: "glab mr --repo X merge" or "git -C . push" get through.
# Only a read-only GitLab token (scope read_api) can stop all changes
DENY=("Bash(*git push*)")
for action in accept approve close comment create del delete for merge new note rebase reopen revoke subscribe todo unsubscribe update; do
	DENY+=("Bash(*glab mr $action*)")
done
for action in cancel delete retry run trigger; do
	DENY+=("Bash(*glab ci $action*)" "Bash(*glab pipe $action*)" "Bash(*glab pipeline $action*)")
done
for flag in "-X" "--method" "-f" "--raw-field" "-F" "--field" "--input" "--form"; do
	DENY+=("Bash(*glab api* $flag*)")
done

# A script file, not an inline command: nested quotes in --command are easy to break
{
	printf '#!%s -l\ncd %q || exit 1\n' "$([ -x /bin/zsh ] && echo /bin/zsh || echo /bin/bash)" "$ROOT"
	[ "$JOB" = verdict ] && printf 'bash %q %q || exit 1\n' "$SKILL/scripts/wait-for-results.sh" "$DIR"
	printf 'exec %q %q --disallowedTools' "$CLAUDE" "Read $DIR/steps/$JOB-brief.md, then read the prompt it names and do that job."
	printf ' %q' "${DENY[@]}"
	echo
} > "$DIR/start-$JOB.sh"
chmod +x "$DIR/start-$JOB.sh"

[ "${AGTERM_ENABLED:-}" = 1 ] || { echo "Not inside agterm. Run this in another terminal: $DIR/start-$JOB.sh" >&2; exit 3; }

agtermctl session new --socket "$AGTERM_SOCKET" --parent "$AGTERM_SESSION_ID" --cwd "$ROOT" \
	--name "$NAME" --no-select --wait --command "$(printf %q "$DIR/start-$JOB.sh")"

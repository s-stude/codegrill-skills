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
SUBJECT_DIR="$(dirname "$DIR")"; RUN="$(basename "$DIR")"
[[ "$RUN" =~ ^run-[0-9]+$ ]] || { echo "$DIR is not a run folder. Collect the context again" >&2; exit 2; }
NAME="$(basename "$SUBJECT_DIR") $RUN $JOB"

# This run and the older ones, the newest first
runs=$("$BASH" "$SKILL/scripts/list-runs.sh" "$SUBJECT_DIR" | sed -n "/^$RUN\$/,\$p")

if [ "$JOB" != verdict ]; then
	[ ! -e "$DIR/steps/$JOB-brief.md" ] || { echo "$JOB was already started in $RUN. To run it again, collect the context again: that makes a new run" >&2; exit 9; }
else
	# The newest start of each lens on the same snapshot. Also without a result: "failed" must not look like "never started"
	sources=""; results=""; left=""
	for prompt in "$SKILL"/prompts/*.md; do
		lens="$(basename "$prompt" .md)"
		[ "$lens" != verdict ] || continue
		from=""
		for run in $runs; do
			if [ -e "$SUBJECT_DIR/$run/steps/$lens-brief.md" ] && cmp -s "$DIR/snapshot-id.txt" "$SUBJECT_DIR/$run/snapshot-id.txt"; then from="$run"; break; fi
		done
		if [ -z "$from" ]; then left="$left $lens"; continue; fi
		sources="$sources$lens $from"$'\n'
		results="$results- $lens: $SUBJECT_DIR/$from/step-results/$lens.md"$'\n'
		[ "$from" = "$RUN" ] || [ -s "$SUBJECT_DIR/$from/step-results/$lens.md" ] ||
			echo "$lens was started in $from and has no result. verdict waits for it. If its session is closed, run $lens again" >&2
	done
	[ -n "$sources" ] || { echo "The verdict job joins the results of other jobs: start at least one of them first" >&2; exit 5; }

	# An old session, also a finished one, can still write the same result file
	old=$("$BASH" "$SKILL/scripts/open-sessions.sh" "$DIR" verdict)
	if [ -n "$old" ]; then
		echo "\"$NAME\" has an open session. Ask the user if it can be closed, then close it and run this again:" >&2
		while read -r id _ status; do
			echo "  agtermctl session close --undoable --target $id    # $status, agterm://session/$id" >&2
		done <<< "$old"
		exit 6
	fi
fi

mkdir -p "$DIR/steps" "$DIR/step-results" "$DIR/evidence/$JOB" "$DIR/work/$JOB"

# Prints the newest verdict of a run that was replaced (verdict-1.md, verdict-2.md...), or nothing
replaced_verdict() {
	local number=1 file=""
	while [ -e "$1/step-results/verdict-$number.md" ]; do
		[ ! -s "$1/step-results/verdict-$number.md" ] || file="$1/step-results/verdict-$number.md"
		number=$((number + 1))
	done
	echo "$file"
}

if [ "$JOB" = verdict ]; then
	if [ -e "$DIR/step-results/verdict.md" ]; then
		number=1
		while [ -e "$DIR/step-results/verdict-$number.md" ]; do number=$((number + 1)); done
		mv "$DIR/step-results/verdict.md" "$DIR/step-results/verdict-$number.md"
	fi

	last=""
	for run in $runs; do
		last="$SUBJECT_DIR/$run/step-results/verdict.md"
		[ -s "$last" ] || last=$(replaced_verdict "$SUBJECT_DIR/$run")
		[ -z "$last" ] || break
	done

	printf '%s' "$sources" > "$DIR/steps/verdict-sources.txt"
	HEADER="
7. The scope of this review:

Results of this review:
${results}Not run on this commit:${left:- none}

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

# A copy of the prompt with the placeholders filled in, because Claude Code fills them only in SKILL.md.
# In a Codex install they are filled in already, so the copy is the same as the prompt
PROMPT="$DIR/steps/$JOB-prompt.md"
skill_path=$(printf '%s' "$SKILL" | sed 's/[\\&#]/\\&/g')
sed -e "s#@@dir@@#$skill_path#g" -e 's#@@skill:\([a-z-]*\)@@#/grill:\1#g' "$SKILL/prompts/$JOB.md" > "$PROMPT"

cat > "$DIR/steps/$JOB-brief.md" <<BRIEF
# Brief: $JOB

1. Your prompt: $PROMPT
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
} > "$DIR/steps/start-$JOB.sh"
chmod +x "$DIR/steps/start-$JOB.sh"

[ "${AGTERM_ENABLED:-}" = 1 ] || { echo "Not inside agterm. Run this in another terminal: $DIR/steps/start-$JOB.sh" >&2; exit 3; }

agtermctl session new --socket "$AGTERM_SOCKET" --parent "$AGTERM_SESSION_ID" --cwd "$ROOT" \
	--name "$NAME" --no-select --wait --command "$(printf %q "$DIR/steps/start-$JOB.sh")"

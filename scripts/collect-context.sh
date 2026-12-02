#!/usr/bin/env bash
# Saves one snapshot of a GitLab MR for all jobs and prints its folder. Read only: it changes nothing in GitLab.
set -euo pipefail

if [ -z "${GITLAB_HOST:-}" ]; then
	echo "GITLAB_HOST is not set: the scripts use gitlab.com. For another GitLab, set GITLAB_HOST to its host name." >&2
fi
export GITLAB_HOST="${GITLAB_HOST:-gitlab.com}"
PROJECT="${GITLAB_PROJECT:?Set GITLAB_PROJECT to the URL-encoded path of the GitLab project, for example group%2Fproject}"
LINK="https://$GITLAB_HOST/${PROJECT//%2F//}/-/merge_requests/"

# "160", "!160", or a link to an MR of this project. The same number in another project is another MR
IID="${1:-}"
case "$IID" in
	"$LINK"*) IID="${IID#"$LINK"}"; IID="${IID%%[/?#]*}" ;;
	!*) IID="${IID#!}" ;;
esac
[[ "$IID" =~ ^[0-9]+$ ]] || { echo "Usage: $0 <MR number or a link that starts with $LINK>" >&2; exit 2; }

MR="projects/$PROJECT/merge_requests/$IID"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
cd "$(git rev-parse --show-toplevel)"
DIR="tmp/grill-change/mr-$IID"
mkdir -p "$DIR"
echo '*' > tmp/grill-change/.gitignore

# Collected aside and published at the end, so a failed run does not leave a mix of old and new files
NEW="$(mktemp -d "tmp/grill-change/.new-$IID-XXXXXX")"
trap 'rm -rf "$NEW"' EXIT

glab api "$MR" > "$NEW/mr.json"
# All that a result depends on. If it changes, the old results are not valid any more
identity() { jq -c '[.sha, .target_branch, .diff_refs, .title, .description]'; }
IDENTITY=$(identity < "$NEW/mr.json")
jq -e '.sha != null and .diff_refs.base_sha != null and .diff_refs.head_sha == .sha' "$NEW/mr.json" > /dev/null || {
	echo "GitLab has not finished preparing the diff of !$IID. Nothing was changed, run it again in a minute" >&2
	exit 5
}
SHA=$(jq -r .sha "$NEW/mr.json")
BASE=$(jq -r .diff_refs.base_sha "$NEW/mr.json")
TARGET=$(jq -r .target_branch "$NEW/mr.json")
TARGET_SHA=$(glab api "projects/$PROJECT/repository/branches/$(jq -rn --arg b "$TARGET" '$b | @uri')" | jq -r .commit.id)

glab api --paginate "$MR/commits?per_page=100" | jq -r '.[] | "\(.short_id) \(.created_at[0:10]) \(.author_name) | \(.title)"' > "$NEW/commits.txt"
glab api --paginate "$MR/notes?per_page=100&sort=asc&order_by=created_at" |
	jq -r '.[] | select(.system | not) | "## @\(.author.username) \(.created_at[0:10])\(if .resolvable then (if .resolved then " (resolved)" else " (open)" end) else "" end)\n\n\(.body)\n"' > "$NEW/notes.md"

have() { git cat-file -e "$1^{commit}" 2>/dev/null; }
get() { have "$1" || GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" git fetch -q origin "$2" 2>/dev/null || true; }
get "$SHA" "refs/merge-requests/$IID/head"
get "$TARGET_SHA" "refs/heads/$TARGET"

if have "$TARGET_SHA"; then
	TARGET_LOCAL="yes"
else
	TARGET_LOCAL="NO, git could not fetch it. The newest local copy is $(git rev-parse -q --verify "origin/$TARGET" || echo none), so a statement about the target branch can be out of date"
fi

if have "$SHA" && have "$BASE"; then
	LOCAL="yes"
	git diff "$BASE" "$SHA" > "$NEW/diff.patch"
	git diff --name-only "$BASE" "$SHA" > "$NEW/files.txt"
else
	LOCAL="NO, git could not fetch it. Use diff.patch"
	glab api --paginate "$MR/diffs?per_page=100" > "$NEW/diffs.json"
	jq -r '.[] | "--- a/\(.old_path)\n+++ b/\(.new_path)\n\(.diff)"' "$NEW/diffs.json" > "$NEW/diff.patch"
	jq -r '.[].new_path' "$NEW/diffs.json" > "$NEW/files.txt"
	CUT=$(jq -r '.[] | select(.too_large or .collapsed) | .new_path' "$NEW/diffs.json" | tr '\n' ' ')
	[ -z "$CUT" ] || LOCAL="$LOCAL. GitLab left out the diff of: $CUT"
	rm "$NEW/diffs.json"
fi

if [ "$(glab api "$MR" | identity)" != "$IDENTITY" ]; then
	echo "!$IID was changed while the data was collected. Nothing was changed here, run it again" >&2
	exit 4
fi

{
	jq -r '"# !\(.iid): \(.title)\n\n- Link: \(.web_url)\n- Author: @\(.author.username), state: \(.state), draft: \(.draft)\n- Branch: \(.source_branch) -> \(.target_branch)\n- Merge status: \(.detailed_merge_status), pipeline: \(.head_pipeline.status // "none")\n- SHA: \(.sha)\n- Base: \(.diff_refs.base_sha) (what the MR is compared with)"' "$NEW/mr.json"
	echo "- Target: $TARGET_SHA ($TARGET now)"
	echo "- SHA and Base are local: $LOCAL"
	echo "- Target is local: $TARGET_LOCAL"
	echo "- Collected: $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "Files here: diff.patch, files.txt ($(wc -l < "$NEW/files.txt" | tr -d ' ') changed), commits.txt, notes.md (comments), mr.json"
	echo
	echo "## Description (written by the author, a claim to check)"
	echo
	jq -r '.description // "(empty)"' "$NEW/mr.json"
} > "$NEW/context.md"

{ printf '%s %s\n' "$IDENTITY" "$TARGET_SHA"; cat "$NEW/notes.md"; } | shasum -a 256 | cut -d' ' -f1 > "$NEW/snapshot-id.txt"

# Results of another state of the MR, its comments or the target branch must not mix with the new ones
if [ -e "$DIR/context.md" ] && ! cmp -s "$NEW/snapshot-id.txt" "$DIR/snapshot-id.txt"; then
	old=$("$BASH" "$SCRIPTS/open-sessions.sh" "$DIR")
	if [ -n "$old" ]; then
		echo "!$IID or its target branch changed, and these sessions still use the old data. Nothing was changed here." >&2
		echo "Ask the user if they can be closed, then close them and run this again:" >&2
		while read -r id job status; do
			echo "  agtermctl session close --undoable --target $id    # $job, $status, agterm://session/$id" >&2
		done <<< "$old"
		exit 6
	fi

	OLD="$DIR/previous/$(date +%Y%m%d-%H%M%S)-$(sed -n 's/^- SHA: \(........\).*/\1/p' "$DIR/context.md")"
	mkdir -p "$OLD"
	find "$DIR" -mindepth 1 -maxdepth 1 ! -name previous -exec mv {} "$OLD/" \;
	echo "The MR or its target branch changed. The old results are now in $OLD: run all the jobs again" >&2
fi

mv "$NEW"/* "$DIR/"
echo "$DIR"

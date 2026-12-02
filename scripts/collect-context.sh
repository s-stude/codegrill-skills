#!/usr/bin/env bash
# Saves one snapshot of a GitLab MR for all jobs and prints its folder. Read only: it changes nothing in GitLab.
set -euo pipefail

IID="${1:-}"
IID="${IID##*/merge_requests/}"
IID="${IID%%[^0-9]*}"
[ -n "$IID" ] || { echo "Usage: $0 <MR number or link>" >&2; exit 2; }

if [ -z "${GITLAB_HOST:-}" ]; then
	echo "GITLAB_HOST is not set: the scripts use gitlab.com. For another GitLab, set GITLAB_HOST to its host name." >&2
fi
export GITLAB_HOST="${GITLAB_HOST:-gitlab.com}"
PROJECT="${GITLAB_PROJECT:?Set GITLAB_PROJECT to the URL-encoded path of the GitLab project, for example group%2Fproject}"
MR="projects/$PROJECT/merge_requests/$IID"

cd "$(git rev-parse --show-toplevel)"
DIR="tmp/grill-mr/$IID"
mkdir -p "$DIR"
echo '*' > tmp/grill-mr/.gitignore

glab api "$MR" > "$DIR/mr.json"
glab api --paginate "$MR/commits?per_page=100" | jq -r '.[] | "\(.short_id) \(.created_at[0:10]) \(.author_name) | \(.title)"' > "$DIR/commits.txt"
glab api --paginate "$MR/notes?per_page=100&sort=asc&order_by=created_at" |
	jq -r '.[] | select(.system | not) | "## @\(.author.username) \(.created_at[0:10])\(if .resolvable then (if .resolved then " (resolved)" else " (open)" end) else "" end)\n\n\(.body)\n"' > "$DIR/notes.md"

SHA=$(jq -r .sha "$DIR/mr.json")
BASE=$(jq -r .diff_refs.base_sha "$DIR/mr.json")

if ! git cat-file -e "$SHA^{commit}" 2>/dev/null; then
	GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" git fetch -q origin "refs/merge-requests/$IID/head" 2>/dev/null || true
fi

if git cat-file -e "$SHA^{commit}" 2>/dev/null && git cat-file -e "$BASE^{commit}" 2>/dev/null; then
	LOCAL="yes"
	git diff "$BASE" "$SHA" > "$DIR/diff.patch"
	git diff --name-only "$BASE" "$SHA" > "$DIR/files.txt"
else
	LOCAL="no: git could not fetch it, use diff.patch (GitLab can cut large files in it)"
	glab api --paginate "$MR/diffs?per_page=100" > "$DIR/diffs.json"
	jq -r '.[] | "--- a/\(.old_path)\n+++ b/\(.new_path)\n\(.diff)"' "$DIR/diffs.json" > "$DIR/diff.patch"
	jq -r '.[].new_path' "$DIR/diffs.json" > "$DIR/files.txt"
	rm "$DIR/diffs.json"
fi

# Other open MRs that change the same files
: > "$DIR/overlaps.txt"
for other in $(glab api --paginate "projects/$PROJECT/merge_requests?state=opened&per_page=100" | jq -r '.[].iid'); do
	[ "$other" = "$IID" ] && continue
	if paths=$(glab api --paginate "projects/$PROJECT/merge_requests/$other/diffs?per_page=100" 2>/dev/null | jq -r '.[].new_path' 2>/dev/null); then
		grep -Fxf "$DIR/files.txt" <<< "$paths" | sed "s/^/!$other /" >> "$DIR/overlaps.txt" || true
	else
		echo "!$other could not be read" >> "$DIR/overlaps.txt"
	fi
done

{
	jq -r '"# !\(.iid): \(.title)\n\n- Link: \(.web_url)\n- Author: @\(.author.username), state: \(.state), draft: \(.draft)\n- Branch: \(.source_branch) -> \(.target_branch)\n- Merge status: \(.detailed_merge_status), pipeline: \(.head_pipeline.status // "none")\n- SHA: \(.sha)\n- Base: \(.diff_refs.base_sha)"' "$DIR/mr.json"
	echo "- Commit is local: $LOCAL"
	echo "- Collected: $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "Files here: diff.patch, files.txt ($(wc -l < "$DIR/files.txt" | tr -d ' ') changed), commits.txt, notes.md (comments), overlaps.txt (open MRs on the same files), mr.json"
	echo
	echo "## Description (written by the author, a claim to check)"
	echo
	jq -r '.description // "(empty)"' "$DIR/mr.json"
} > "$DIR/context.md"

echo "$DIR"

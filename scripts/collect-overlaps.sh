#!/usr/bin/env bash
# Writes which other open MRs change the same files to <run folder>/evidence/conflicts/overlaps.txt. Read only: it changes nothing in GitLab.
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] && [ -f "$DIR/paths.txt" ] || { echo "Usage: $0 <run folder>" >&2; exit 2; }

if [ -z "${GITLAB_HOST:-}" ]; then
	echo "GITLAB_HOST is not set: the scripts use gitlab.com. For another GitLab, set GITLAB_HOST to its host name." >&2
fi
export GITLAB_HOST="${GITLAB_HOST:-gitlab.com}"
PROJECT="${GITLAB_PROJECT:?Set GITLAB_PROJECT to the URL-encoded path of the GitLab project, for example group%2Fproject}"
OUT="$DIR/evidence/conflicts/overlaps.txt"
mkdir -p "$(dirname "$OUT")"
# The MRs of the same branch: the change does not conflict with itself
OWN=""
[ ! -f "$DIR/own-mr.txt" ] || OWN=" $(tr '\n' ' ' < "$DIR/own-mr.txt")"

if ! open=$(glab api --paginate "projects/$PROJECT/merge_requests?state=opened&per_page=100" | jq -r '.[].iid'); then
	echo "INCOMPLETE: the list of open MRs could not be read" | tee "$OUT" >&2
	exit 1
fi

checked=0
unread=""
: > "$OUT"
for other in $open; do
	[[ "$OWN" == *" $other "* ]] && continue
	if paths=$(glab api --paginate "projects/$PROJECT/merge_requests/$other/diffs?per_page=100" 2>/dev/null | jq -r '.[] | .old_path, .new_path' 2>/dev/null | sort -u); then
		checked=$((checked + 1))
		{ grep -Fxf "$DIR/paths.txt" <<< "$paths" || true; } | sed "s/^/!$other /" >> "$OUT"
	else
		unread="$unread !$other"
	fi
done

if [ ! -s "$OUT" ]; then
	if [ -z "$unread" ]; then echo "No other open MR changes the same files."; else echo "No overlaps in the MRs that were read."; fi >> "$OUT"
fi
echo "Checked $checked open MRs.${unread:+ INCOMPLETE, could not read:$unread}" >> "$OUT"
cat "$OUT"
[ -z "$unread" ]

#!/usr/bin/env bash
# Saves every conversation of past MRs, with its images, in <context folder>/past. Read only: it changes nothing in GitLab.
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] && [ $# -ge 2 ] || { echo "Usage: $0 <context folder> <MR number>..." >&2; exit 2; }
shift

if [ -z "${GITLAB_HOST:-}" ]; then
	echo "GITLAB_HOST is not set: the scripts use gitlab.com. For another GitLab, set GITLAB_HOST to its host name." >&2
fi
export GITLAB_HOST="${GITLAB_HOST:-gitlab.com}"
export PROJECT="${GITLAB_PROJECT:?Set GITLAB_PROJECT to the URL-encoded path of the GitLab project, for example group%2Fproject}"
mkdir -p "$DIR/past"
failed=0

for iid in "$@"; do
	iid="${iid#!}"
	out="$DIR/past/$iid.md"

	if ! mr=$(glab api "projects/$PROJECT/merge_requests/$iid" 2>/dev/null) ||
		! threads=$(glab api --paginate "projects/$PROJECT/merge_requests/$iid/discussions?per_page=100" 2>/dev/null); then
		echo "!$iid: could not be read" >&2
		failed=1
		continue
	fi

	{
		jq -r '"# !\(.iid): \(.title)\n\n\(.web_url)\nAuthor @\(.author.username), \(.state), created \(.created_at[0:10]), merged \(.merged_at // "never" | .[0:10]), closed \(.closed_at // "never" | .[0:10])\n\n## Description\n\n\(.description // "(empty)")\n"' <<< "$mr"
		jq -r '.[] | select(any(.notes[]; .system | not)) |
			(.notes | map(select(.resolvable))) as $resolvable |
			"## Thread\(if ($resolvable | length) == 0 then "" elif all($resolvable[]; .resolved) then " (resolved)" else " (open)" end)\(if .notes[0].position then " on \(.notes[0].position.new_path):\(.notes[0].position.new_line // .notes[0].position.old_line)" else "" end)\n",
			(.notes[] | select(.system | not) | "@\(.author.username) \(.created_at[0:10]) note_\(.id): \(.body)\n")' <<< "$threads"
	} > "$out"

	# "<path in GitLab> <local name>" per image. A long MR has dozens of them, so they are downloaded in parallel
	list=$(grep -oE '/uploads/[0-9a-f]{32}/[^) "]+\.(png|jpe?g|gif|webp)' "$out" | sort -u |
		awk -F/ -v iid="$iid" '{ print $0, iid "-" substr($3, 1, 8) "-" $4 }' || true)
	images=0
	if [ -n "$list" ]; then
		(cd "$DIR/past" && xargs -P 8 -n 2 bash -c 'glab api "projects/$PROJECT$1" > "$2" 2>/dev/null || rm -f "$2"' _ <<< "$list") || true

		while read -r path image; do
			if [ -s "$DIR/past/$image" ]; then
				sed -i.bak "s#($path)#($image)#g" "$out" && rm "$out.bak"
				images=$((images + 1))
			else
				echo "!$iid: image $path could not be read" >&2
			fi
		done <<< "$list"
	fi

	expected=$(jq -r .user_notes_count <<< "$mr")
	saved=$(jq -s '[.[][] | .notes[] | select(.system | not)] | length' <<< "$threads")
	other=$({ grep -oE '/uploads/[0-9a-f]{32}/[^) "]+' "$out" || true; } | sort -u | wc -l | tr -d ' ')
	echo "!$iid: $saved of $expected comments, $images images, $other other files (video, PDF) not downloaded -> $out"
done

exit $failed

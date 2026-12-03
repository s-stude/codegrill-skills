#!/usr/bin/env bash
# Saves one snapshot of a change for all jobs and prints its folder. Read only: it changes nothing in GitLab, and in git it only fetches.
set -euo pipefail

if [ -z "${GITLAB_HOST:-}" ]; then
	echo "GITLAB_HOST is not set: the scripts use gitlab.com. For another GitLab, set GITLAB_HOST to its host name." >&2
fi
export GITLAB_HOST="${GITLAB_HOST:-gitlab.com}"
PROJECT="${GITLAB_PROJECT:?Set GITLAB_PROJECT to the URL-encoded path of the GitLab project, for example group%2Fproject}"
LINK="https://$GITLAB_HOST/${PROJECT//%2F//}/-/merge_requests/"
MRS="projects/$PROJECT/merge_requests"

usage() {
	cat >&2 <<USAGE
Usage: $0 <subject> [--target <branch to merge into>] [--goal <the purpose in the words of the user>]
Subjects:
  mr <number or a link that starts with $LINK>
  remote <branch in origin>
  branch [local branch, the current one by default]
  range <commit before the first one>..<last commit>
USAGE
	exit 2
}
stop() { echo "$1" >&2; exit "${2:-7}"; }

KIND="${1:-}"; VALUE=""; TARGET=""; GOAL=""
[ $# -eq 0 ] || shift
case "${1:-}" in ""|--*) ;; *) VALUE="$1"; shift ;; esac
while [ $# -gt 0 ]; do
	[ $# -ge 2 ] && [ -n "$2" ] || usage
	case "$1" in
		--target) TARGET="${2#origin/}" ;;
		--goal) GOAL="$2" ;;
		*) usage ;;
	esac
	shift 2
done

SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
cd "$(git rev-parse --show-toplevel)"
mkdir -p tmp/grill-change
echo '*' > tmp/grill-change/.gitignore

# Collected aside and published at the end, so a failed run does not leave a mix of old and new files
NEW="$(mktemp -d "tmp/grill-change/.new-XXXXXX")"
trap 'rm -rf "$NEW"' EXIT
: > "$NEW/own-mr.txt"    # always written, so the list of an earlier run cannot stay

WARNINGS=""
warn() { WARNINGS="$WARNINGS- Warning: $1"$'\n'; }
uri() { jq -rn --arg value "$1" '$value | @uri'; }
commit_of() { git rev-parse -q --verify "$1^{commit}"; }
have() { git cat-file -e "$1^{commit}" 2>/dev/null; }
fetch() { GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" git fetch -q --no-tags origin "$1" 2>/dev/null; }
api_head() { glab api "projects/$PROJECT/repository/branches/$(uri "$1")" 2>/dev/null | jq -er .commit.id; }
# Prints the present commit of a branch in origin. Git often has no SSH key here while the GitLab API works:
# then the commit can still be local from an earlier fetch
origin_head() {
	local sha
	if fetch "+refs/heads/$1:refs/remotes/origin/$1"; then commit_of "refs/remotes/origin/$1"; return; fi
	sha=$(api_head "$1") && have "$sha" && echo "$sha"
}
# All that a result depends on. If it changes, the old results are not valid any more
identity() { jq -c '[.sha, .target_branch, .diff_refs, .title, .description]'; }

IID=""    # the MR whose text and comments belong to the subject
MR_IDENTITY=""
save_mr() {
	glab api "$MRS/$1" > "$NEW/mr.json" &&
		glab api --paginate "$MRS/$1/notes?per_page=100&sort=asc&order_by=created_at" > "$NEW/notes.json" &&
		jq -r '.[] | select(.system | not) | "## @\(.author.username) \(.created_at[0:10])\(if .resolvable then (if .resolved then " (resolved)" else " (open)" end) else "" end)\n\n\(.body)\n"' "$NEW/notes.json" > "$NEW/notes.md" &&
		MR_IDENTITY=$(identity < "$NEW/mr.json") && rm "$NEW/notes.json" && IID="$1"
}

branch_mrs() {
	glab api --paginate "$MRS?state=all&per_page=100&source_branch=$(uri "$1")" 2>/dev/null | jq -ce '[.[] | select(.source_project_id == .project_id)]' 2>/dev/null
}
merged_of() { jq -r '.[] | select(.state == "merged") | "\(.iid) \(.sha) \(.squash_commit_sha // .merge_commit_sha // .sha) \(.target_branch)"'; }

MERGED=""    # "<number> <commit> <its commit in the target> <target>" for each merged MR of the branch
# The MRs of a branch. Sets OWN, TARGET if the user did not give one, and MERGED
find_own_mr() {
	local list found
	if ! list=$(branch_mrs "$1"); then
		OWN="UNKNOWN, GitLab could not be read"
		warn "GitLab could not be read, so an open MR of this branch can exist. Its text and comments are not here. It was also not checked if the branch is already merged"
		return
	fi
	MERGED=$(merged_of <<< "$list")
	list=$(jq -c '[.[] | select(.state == "opened")]' <<< "$list")
	jq -r '.[].iid' <<< "$list" > "$NEW/own-mr.txt"
	found=$(jq -r --arg target "$TARGET" '.[] | select($target == "" or .target_branch == $target) | "\(.iid) \(.target_branch)"' <<< "$list")
	case "$found" in
		"") OWN="none, no open MR of $1${TARGET:+ into $TARGET}" ;;
		*$'\n'*) stop "The branch $1 has more than one open MR (number and target): $(tr '\n' ',' <<< "$found") choose one with --target" ;;
		*) OWN="${found%% *}"; TARGET="${found#* }" ;;
	esac
}

# Sets TARGET_SHA from a fresh copy of the branch to merge into
find_target() {
	TARGET="${TARGET:-master}"
	TARGET_LOCAL="yes"
	TARGET_SHA=$(origin_head "$TARGET") && return
	TARGET_SHA=$(commit_of "refs/remotes/origin/$TARGET") || stop "The branch $TARGET could not be fetched from origin: it does not exist, or there is no connection"
	TARGET_LOCAL="yes, but git could not fetch it, so it can be out of date"
	warn "origin/$TARGET could not be fetched. The base and each statement about $TARGET can be out of date"
}

# Is all of a commit in the target today? Then a merge of it changes nothing. 0: yes, 1: no, 2: git could not compare
in_target() {
	local tree target_tree code=0
	tree=$(git merge-tree --write-tree --no-messages "$TARGET_SHA" "$1" 2>/dev/null) || code=$?
	[ "$code" -le 1 ] || return 2
	[ "$code" -eq 0 ] || return 1
	target_tree=$(git rev-parse "$TARGET_SHA^{tree}") || return 2
	[ "$tree" = "$target_tree" ]
}

# A squash merge leaves no trace in git: the commits of the branch still look new. Only the MR tells that they are in the target
check_merged() {
	local iid head landed target part present
	while read -r iid head landed target; do
		[ "$target" = "$TARGET" ] || continue
		# The branch has merged the target since then, so the base has these commits and the diff is correct
		[ "$SHA" = "$head" ] || ! have "$landed" || ! git merge-base --is-ancestor "$landed" "$BASE" || continue
		if ! have "$head"; then
			warn "!$iid of this branch is already merged into $TARGET, at a commit that is not local (${head:0:8}). A part of this change can be in $TARGET already"
			continue
		fi

		if git merge-base --is-ancestor "$SHA" "$head"; then
			part="all"
		elif git merge-base --is-ancestor "$head" "$SHA" && ! git merge-base --is-ancestor "$head" "$BASE"; then
			part="a part"
		else
			continue
		fi

		# The MR proves only that it was merged once. A revert or a later change of the same lines look the same to git
		present=0
		in_target "$head" || present=$?
		if [ "$present" -gt 1 ]; then
			warn "ASK THE USER FIRST: !$iid was merged into $TARGET with $part of these commits. It was not checked if their code is still there, because git merge-tree failed. The review has all the commits"
		elif [ "$present" -eq 1 ]; then
			warn "ASK THE USER FIRST: !$iid was merged into $TARGET with $part of these commits, but $TARGET has changed or reverted that code since then. This can be an old branch that nobody needs, or a second try after a revert. The review has all the commits"
		elif [ "$part" = all ]; then
			# An open MR with the same commits means that they are proposed again, for example after a revert
			[[ "$KIND" = range || "$OWN" =~ ^[0-9]+$ ]] ||
				stop "$SUBJECT was already merged into $TARGET: !$iid had all its commits. To review them in spite of that, use: mr $iid"
			warn "These commits were already merged into $TARGET with !$iid"
		else
			warn "!$iid is already merged into $TARGET with the commits up to ${head:0:8}, and they look new here. For only the later commits, use: range ${head:0:8}..${SHA:0:8}"
		fi
	done <<< "$MERGED"
}

# Each changed path with its modes and full file ids before and after. The text of a diff is not a proof: the same lines can be in two functions
changes_of() { git diff --raw --no-abbrev --no-renames "$1" "$2"; }

# The range is in the target, so git has nothing to compare it with. Its merged MR still has the base and the changes
stop_in_target() {
	local list iid refs base head other="" changes
	list=$(glab api --paginate "projects/$PROJECT/repository/commits/$SHA/merge_requests?per_page=100" 2>/dev/null |
		jq -r --arg target "$TARGET" '.[] | select(.state == "merged" and .target_branch == $target) | .iid') ||
		stop "$SUBJECT is already in $TARGET. GitLab could not be read, so its MR is not known. Find it and use: mr <number>"
	changes=$(changes_of "$BASE" "$SHA")
	for iid in $list; do
		other="$other !$iid"
		refs=$(glab api "$MRS/$iid" 2>/dev/null | jq -er '.diff_refs | "\(.base_sha) \(.head_sha)"') || continue
		base="${refs% *}"; head="${refs#* }"
		have "$head" || fetch "refs/merge-requests/$iid/head" || true
		have "$base" && have "$head" || continue
		if [ "$changes" = "$(changes_of "$base" "$head")" ]; then
			stop "$SUBJECT is already in $TARGET. !$iid was merged with the same changes. To review them, use: mr $iid"
		fi
	done
	[ -z "$other" ] || stop "$SUBJECT is already in $TARGET. Its last commit came with$other, but it was not proved that the changes are the same"
	stop "$SUBJECT is already in $TARGET, and GitLab has no merged MR for its last commit"
}

warn_conflicts() {
	local out code=0
	out=$(git -c core.quotePath=false merge-tree --write-tree --name-only --no-messages "$TARGET_SHA" "$SHA" 2>/dev/null) || code=$?
	case $code in
		0) ;;
		1) warn "The merge into $TARGET has conflicts in: $(tail -n +2 <<< "$out" | tr '\n' ' ')" ;;
		*) warn "Conflicts with $TARGET were not checked: git merge-tree failed, it needs git 2.38 or newer" ;;
	esac
}

warn_uncommitted() {
	[ -z "$1" ] || [ -z "$(git --no-optional-locks -C "$1" status --porcelain 2>/dev/null)" ] ||
		warn "There are uncommitted changes in $(basename "$1"). They are not part of this review"
}

subject_mr() {
	# "160", "!160", or a link to an MR of this project. The same number in another project is another MR
	local iid="$VALUE"
	case "$iid" in
		"$LINK"*) iid="${iid#"$LINK"}"; iid="${iid%%[/?#]*}" ;;
		!*) iid="${iid#!}" ;;
	esac
	[[ "$iid" =~ ^[0-9]+$ ]] && [ -z "$TARGET" ] || usage
	SUBJECT="mr $iid"; FOLDER="mr-$iid"; OWN="$iid"

	save_mr "$iid" || stop "!$iid could not be read" 1
	jq -e '.sha != null and .diff_refs.base_sha != null and .diff_refs.head_sha == .sha' "$NEW/mr.json" > /dev/null ||
		stop "GitLab has not finished preparing the diff of !$iid. Nothing was changed, run it again in a minute" 5
	SHA=$(jq -r .sha "$NEW/mr.json")
	BASE=$(jq -r .diff_refs.base_sha "$NEW/mr.json")
	TARGET=$(jq -r .target_branch "$NEW/mr.json")
	TARGET_SHA=$(api_head "$TARGET") || stop "The target branch $TARGET of !$iid could not be read" 1
	echo "$iid" > "$NEW/own-mr.txt"

	have "$SHA" || fetch "refs/merge-requests/$iid/head" || true
	have "$TARGET_SHA" || fetch "refs/heads/$TARGET" || true
	if have "$TARGET_SHA"; then
		TARGET_LOCAL="yes"
	else
		TARGET_LOCAL="NO, git could not fetch it. The newest local copy is $(commit_of "refs/remotes/origin/$TARGET" || echo none), so a statement about the target branch can be out of date"
	fi

	# The merge status of a draft does not show a conflict
	[ "$(jq -r .state "$NEW/mr.json")" = opened ] || return 0
	if have "$SHA" && have "$TARGET_SHA"; then
		warn_conflicts
	elif jq -e .has_conflicts "$NEW/mr.json" > /dev/null; then
		warn "The merge into $TARGET has conflicts. GitLab does not say in which files"
	else
		warn "Conflicts with $TARGET were not checked, because the commits are not local"
	fi

	# An older MR of the same branch. The MR of a fork has a branch with the same name in another project
	jq -e '.source_project_id == .project_id' "$NEW/mr.json" > /dev/null || return 0
	local list
	if have "$SHA" && have "$BASE" && have "$TARGET_SHA" && list=$(branch_mrs "$(jq -r .source_branch "$NEW/mr.json")"); then
		MERGED=$(merged_of <<< "$list")
		check_merged
	else
		warn "It was not checked if an older MR of this branch is already merged"
	fi
}

# The common part of a local and a remote branch: $1 is the name, SHA is known
branch_against_target() {
	find_own_mr "$1"
	find_target
	BASE=$(git merge-base "$TARGET_SHA" "$SHA") || stop "$SUBJECT and $TARGET have no common commit"
	check_merged
	warn_conflicts
	[[ "$OWN" =~ ^[0-9]+$ ]] || return 0

	local iid="$OWN"
	if ! save_mr "$iid" 2>/dev/null; then
		rm -f "$NEW/mr.json" "$NEW/notes.json" "$NEW/notes.md"
		OWN="UNKNOWN, !$iid could not be read"
		warn "The own MR !$iid could not be read. Its text and comments are not here"
		return
	fi
	# The target and the base come from the list of MRs, which was read earlier
	jq -e --arg source "$1" --arg target "$TARGET" '.source_branch == $source and .target_branch == $target and .state == "opened"' "$NEW/mr.json" > /dev/null ||
		stop "!$iid was changed while the data was collected. Nothing was changed here, run it again" 4
	local head
	head=$(jq -r .sha "$NEW/mr.json")
	[ "$head" = "$SHA" ] || warn "The own MR !$iid is at the commit ${head:0:8}, and this review is about ${SHA:0:8}. The comments and the pipeline of the MR are about its commit"
}

subject_branch() {
	local name="${VALUE:-$(git symbolic-ref -q --short HEAD || true)}"
	[ -n "$name" ] || stop "No branch is checked out here. Give a branch name or a range"
	# show-ref, because rev-parse also accepts "name~1"
	git show-ref --verify --quiet "refs/heads/$name" && SHA=$(commit_of "refs/heads/$name") || stop "There is no local branch $name. For a branch in origin, use: remote $name"
	SUBJECT="branch $name"; FOLDER="branch-$(LC_ALL=C; echo "${name//[^A-Za-z0-9._-]/-}")"

	warn_uncommitted "$(git worktree list --porcelain | awk -v branch="branch refs/heads/$name" '/^worktree / { dir = substr($0, 10) } $0 == branch { print dir }')"
	local remote
	remote=$(commit_of "refs/remotes/origin/$name" || true)
	[ -z "$remote" ] || [ "$remote" = "$SHA" ] ||
		warn "The last known origin/$name is at another commit (${remote:0:8}). This review is about the local branch"
	branch_against_target "$name"
}

subject_remote() {
	local name="${VALUE#origin/}"
	[ -n "$name" ] || usage
	SHA=$(origin_head "$name") || stop "The branch $name could not be fetched from origin: it does not exist, or git has no access. The user can run \"git fetch origin $name\" and try again"
	SUBJECT="remote $name"; FOLDER="remote-$(LC_ALL=C; echo "${name//[^A-Za-z0-9._-]/-}")"
	branch_against_target "$name"
}

subject_range() {
	case "$VALUE" in *...*) usage ;; ?*..?*) ;; *) usage ;; esac
	BASE=$(commit_of "${VALUE%%..*}") || stop "There is no commit ${VALUE%%..*}"
	SHA=$(commit_of "${VALUE#*..}") || stop "There is no commit ${VALUE#*..}"
	SUBJECT="range ${BASE:0:8}..${SHA:0:8}"; FOLDER="range-${BASE:0:8}-${SHA:0:8}"
	git merge-base --is-ancestor "$BASE" "$SHA" || stop "${BASE:0:8} is not before ${SHA:0:8} in the same line of commits. Only consecutive commits can be reviewed"

	local branch later
	branch=$(git symbolic-ref -q --short HEAD || true)
	if git merge-base --is-ancestor "$SHA" HEAD; then
		later=$(git rev-list --count "$SHA..HEAD")
		[ "$later" = 0 ] || warn "The current branch has $later later commit(s). They can already have a fix or the tests"
		[ -z "$branch" ] || find_own_mr "$branch"
	else
		warn "These commits are not in the current branch"
	fi
	# The text of the MR is about the full branch. Its number is only needed to leave it out of the overlaps
	OWN="not used, the review is only about these commits"
	find_target
	[ "$BASE" = "$SHA" ] || ! git merge-base --is-ancestor "$SHA" "$TARGET_SHA" || stop_in_target
	[ "$(git merge-base "$TARGET_SHA" "$BASE" || true)" = "$(git merge-base "$TARGET_SHA" "$SHA" || true)" ] ||
		stop "The range has commits of $TARGET: it goes over a merge of $TARGET, or it starts before the branch. Their changes would look like yours. Use a range after that point, or the full branch"
	check_merged
	warn_uncommitted "$PWD"
}

case "$KIND" in
	mr|remote|branch|range) "subject_$KIND" ;;
	*) usage ;;
esac

SUBJECT_DIR="tmp/grill-change/$FOLDER"
LAST=""    # the newest run of this subject
for run in $("$BASH" "$SCRIPTS/list-runs.sh" "$SUBJECT_DIR"); do
	if [ -e "$SUBJECT_DIR/$run/context.md" ]; then LAST="$SUBJECT_DIR/$run"; break; fi
done
if [ -n "$LAST" ] && ! grep -qxF -- "- Subject: $SUBJECT" "$LAST/context.md"; then
	stop "$SUBJECT_DIR belongs to another subject: $(sed -n 's/^- Subject: //p' "$LAST/context.md"). Move that folder away first"
fi

if have "$SHA" && have "$BASE"; then
	LOCAL="yes"
	git diff "$BASE" "$SHA" > "$NEW/diff.patch"
	git -c core.quotePath=false diff --name-only "$BASE" "$SHA" > "$NEW/files.txt"
	git -c core.quotePath=false diff --no-renames --name-only "$BASE" "$SHA" > "$NEW/paths.txt"
	git log --format='%h %ad %an | %s%n%n%b' --date=short "$BASE..$SHA" > "$NEW/commits.txt"
	COMMITS=$(git rev-list --count "$BASE..$SHA")
else
	LOCAL="NO, git could not fetch it. Use diff.patch"
	glab api --paginate "$MRS/$IID/commits?per_page=100" > "$NEW/commits.json"
	jq -r '.[] | "\(.short_id) \(.created_at[0:10]) \(.author_name) | \(.message)"' "$NEW/commits.json" > "$NEW/commits.txt"
	COMMITS=$(jq -s 'map(length) | add' "$NEW/commits.json")
	glab api --paginate "$MRS/$IID/diffs?per_page=100" > "$NEW/diffs.json"
	jq -r '.[] | "--- a/\(.old_path)\n+++ b/\(.new_path)\n\(.diff)"' "$NEW/diffs.json" > "$NEW/diff.patch"
	jq -r '.[].new_path' "$NEW/diffs.json" > "$NEW/files.txt"
	jq -r '.[] | .old_path, .new_path' "$NEW/diffs.json" | sort -u > "$NEW/paths.txt"
	CUT=$(jq -r '.[] | select(.too_large or .collapsed) | .new_path' "$NEW/diffs.json" | tr '\n' ' ')
	[ -z "$CUT" ] || LOCAL="$LOCAL. GitLab left out the diff of: $CUT"
	rm "$NEW/diffs.json" "$NEW/commits.json"
fi
[ -s "$NEW/files.txt" ] || stop "Nothing to review: $SUBJECT has no changes against ${BASE:0:8}"

if [ -n "$IID" ] && [ "$(glab api "$MRS/$IID" | identity)" != "$MR_IDENTITY" ]; then
	stop "!$IID was changed while the data was collected. Nothing was changed here, run it again" 4
fi

DESCRIPTION=""
[ -z "$IID" ] || DESCRIPTION=$(jq -r '.description // ""' "$NEW/mr.json")
GOAL_SOURCE="${GOAL:+the words of the user}"
[ -z "$DESCRIPTION" ] || GOAL_SOURCE="${GOAL_SOURCE:+$GOAL_SOURCE, }the description of !$IID"

{
	if [ "$KIND" = mr ]; then jq -r '"# !\(.iid): \(.title)\n"' "$NEW/mr.json"; else printf '# %s\n\n' "$SUBJECT"; fi
	echo "- Subject: $SUBJECT"
	echo "- SHA: $SHA"
	echo "- Base: $BASE (what the change is compared with)"
	echo "- Target: $TARGET_SHA ($TARGET now)"
	echo "- Commits: $COMMITS"
	if [ -n "$IID" ]; then
		jq -r '"- Own MR: !\(.iid) \(.title)\n  - Link: \(.web_url)\n  - Author: @\(.author.username), state: \(.state), draft: \(.draft)\n  - Branch: \(.source_branch) -> \(.target_branch)\n  - Merge status: \(.detailed_merge_status), pipeline: \(.head_pipeline.status // "none")"' "$NEW/mr.json"
	else
		echo "- Own MR: $OWN"
	fi
	echo "- Goal source: ${GOAL_SOURCE:-only the commit messages, a weak source}"
	echo "- SHA and Base are local: $LOCAL"
	echo "- Target is local: $TARGET_LOCAL"
	printf '%s' "$WARNINGS"
	echo "- Collected: $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "Files here: diff.patch, files.txt ($(wc -l < "$NEW/files.txt" | tr -d ' ') changed), paths.txt (the same with the old names of renamed files), commits.txt${IID:+, notes.md (comments of the own MR), mr.json}"
	[ -z "$GOAL" ] || printf '\n## Goal (the words of the user)\n\n%s\n' "$GOAL"
	[ -z "$DESCRIPTION" ] || printf '\n## Description of !%s (written by the author, a claim to check)\n\n%s\n' "$IID" "$DESCRIPTION"
	[ -n "$GOAL_SOURCE" ] || { printf '\n## Commit messages (there is no other text about the goal)\n\n'; cat "$NEW/commits.txt"; }
} > "$NEW/context.md"

{
	printf '%s\n' "$SUBJECT" "$SHA" "$BASE" "$TARGET" "$TARGET_SHA" "$GOAL" "$OWN" "$MR_IDENTITY"
	sort "$NEW/own-mr.txt"
	[ -z "$IID" ] || cat "$NEW/notes.md"
} | shasum -a 256 | cut -d' ' -f1 > "$NEW/snapshot-id.txt"

SAME=""
if [ -n "$LAST" ] && cmp -s "$NEW/snapshot-id.txt" "$LAST/snapshot-id.txt"; then SAME=yes; fi

# Without GitLab, the same commit looks different, and the new run could not use the good results of the last one
if [ -n "$LAST" ] && [ -z "$SAME" ] && [[ "$OWN" = UNKNOWN* ]] && grep -qxF -- "- SHA: $SHA" "$LAST/context.md" && ! grep -q '^- Own MR: UNKNOWN' "$LAST/context.md"; then
	stop "GitLab could be read for the last run of this commit, $LAST, and it cannot be read now. Nothing was changed. Give this shell access to GitLab (glab auth status) and run it again" 4
fi

if [ -n "$LAST" ] && [ -z "$(find "$LAST/steps" -name '*-brief.md' 2>/dev/null)" ]; then
	# Nobody started a job there
	DIR="$LAST"
	find "$DIR" -maxdepth 1 -type f -delete
else
	if [ -n "$SAME" ]; then
		echo "The data did not change since $LAST. The verdict of the new run also uses the results that are there" >&2
	elif [ -n "$LAST" ]; then
		echo "The commit, the goal, the MR or the target branch changed since $LAST. A lens that does not run again is not checked on this commit" >&2
	elif [ -e "$SUBJECT_DIR/context.md" ]; then
		echo "$SUBJECT_DIR has files of an older version of this skill. They stay there and are not read, so the verdict cannot compare with them" >&2
	fi

	mkdir -p "$SUBJECT_DIR"
	newest=$("$BASH" "$SCRIPTS/list-runs.sh" "$SUBJECT_DIR" | head -n 1)
	newest="${newest#run-}"
	number=$((10#${newest:-0} + 1))
	# mkdir fails if another process took the number first
	until DIR="$SUBJECT_DIR/$(printf 'run-%03d' "$number")" && mkdir "$DIR" 2>/dev/null; do
		[ -e "$DIR" ] || stop "$DIR could not be created" 1
		number=$((number + 1))
	done
fi

mv "$NEW"/* "$DIR/"
echo "$DIR"

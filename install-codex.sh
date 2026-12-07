#!/usr/bin/env bash
# Installs grill for Codex: a shared folder grill/ and one skill grill-<lens>/ for each lens, with the placeholders filled in.
# Codex has no plugins in this form, so it gets what Claude Code gets from .claude-plugin. Run it again after each update.
set -euo pipefail

SOURCE="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-$HOME/.agents/skills}"
MARKER=".grill-install"

[ "$#" -le 1 ] && [ "${1:-}" != -h ] && [ "${1:-}" != --help ] || {
	echo "Usage: $0 [skills folder of Codex, default ~/.agents/skills]" >&2
	exit 2
}

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"
SHARED="$TARGET/grill"
LENSES="$(cd "$SOURCE/skills" && ls)"

# Never replace a folder that this script did not make
for name in grill $(printf 'grill-%s\n' $LENSES); do
	folder="$TARGET/$name"
	if [ -e "$folder" ] && [ "$(cat "$folder/$MARKER" 2>/dev/null)" != "$folder" ]; then
		echo "$folder was not made by $0. Move it away and run again" >&2
		exit 3
	fi
done

# Also the folders of lenses that are not in the source any more
for folder in "$TARGET"/grill "$TARGET"/grill-*; do
	[ -d "$folder" ] && [ "$(cat "$folder/$MARKER" 2>/dev/null)" = "$folder" ] && rm -rf "$folder"
done

shared_path=$(printf '%s' "$SHARED" | sed 's/[\\&#]/\\&/g')

# Copies one file and fills the placeholders in Markdown
put() {
	mkdir -p "$(dirname "$2")"
	cp -p "$1" "$2"
	[[ "$1" == *.md ]] || return 0
	# The line that tells Claude Code what the placeholders mean goes away with the placeholders
	sed -e "s#\${CLAUDE_PLUGIN_ROOT}#$shared_path#g" \
		-e "s#@@dir@@#$shared_path#g" \
		-e 's#@@skill:\([a-z-]*\)@@#$grill-\1#g' "$1" |
		if [ "$(basename "$1")" = SKILL.md ]; then sed '/^Placeholders: /d' | cat -s; else cat; fi > "$2"
}

# In a git clone, only the files of the repo: not .idea/ or other local folders
list_files() {
	if git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		(cd "$1" && git ls-files) | while read -r file; do
			[ ! -f "$1/$file" ] || echo "./$file"
		done
	else
		(cd "$1" && find . -type f ! -path './.*')
	fi | while read -r file; do
		[ "$(basename "$file")" = .DS_Store ] || echo "$file"
	done
}

mkdir -p "$SHARED"
printf '%s\n' "$SHARED" > "$SHARED/$MARKER"
list_files "$SOURCE" | while read -r file; do
	case "$file" in ./.claude-plugin/* | ./skills/* | ./tmp/* | ./README.md | ./install-codex.sh) continue ;; esac
	put "$SOURCE/${file#./}" "$SHARED/${file#./}"
done

for lens in $LENSES; do
	folder="$TARGET/grill-$lens"
	mkdir -p "$folder"
	printf '%s\n' "$folder" > "$folder/$MARKER"
	list_files "$SOURCE/skills/$lens" | while read -r file; do
		put "$SOURCE/skills/$lens/${file#./}" "$folder/${file#./}"
	done
	sed -i.bak "1,/^name: /s/^name: .*/name: grill-$lens/" "$folder/SKILL.md" && rm "$folder/SKILL.md.bak"
done

# Only the Markdown: the scripts hold the placeholders in their own code
left=$(grep -rlE --include='*.md' '@@[a-z:-]+@@|CLAUDE_PLUGIN_ROOT|/grill:' "$SHARED" "$TARGET"/grill-* 2>/dev/null || true)
[ -z "$left" ] || { echo "Placeholders are left in: $left" >&2; exit 4; }

echo "Installed grill for Codex in $TARGET: grill/ and $(printf 'grill-%s ' $LENSES)"
echo "Use it in Codex as \$grill-change, \$grill-bugs and so on. The jobs run in agterm companion sessions with the claude CLI."

#!/usr/bin/env bash
# Lists the line numbers in the docs (`file.ts:12`) that have another text after the change, in <run folder>/work/docs/searches/lines.txt. Read only.
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] && [ -f "$DIR/context.md" ] || { echo "Usage: $0 <run folder>" >&2; exit 2; }

SHA=$(sed -n 's/^- SHA: //p' "$DIR/context.md" | cut -d ' ' -f 1)
BASE=$(sed -n 's/^- Base: //p' "$DIR/context.md" | cut -d ' ' -f 1)
git cat-file -e "$SHA^{commit}" && git cat-file -e "$BASE^{commit}" || { echo "The SHA or the base is not local" >&2; exit 1; }

OUT="$DIR/work/docs/searches/lines.txt"
mkdir -p "$(dirname "$OUT")"
changed=$(git -c core.quotePath=false diff --no-renames --name-only "$BASE" "$SHA")
refs=$(git -c core.quotePath=false grep -noIE '[A-Za-z0-9_./-]+\.[a-z]+:[0-9]+([,-][0-9]+)*' "$SHA" -- '*.md' ':(exclude)docs/superpowers' || true)

lines() { git show "$1:$2" 2> /dev/null | sed -n "${3}p" || true; }

: > "$OUT"
while IFS=: read -r _ doc at file numbers; do
	[ -n "$file" ] || continue
	while IFS= read -r path; do
		[[ "/$path" == */"${file#./}" ]] || continue
		for range in ${numbers//,/ }; do
			before=$(lines "$BASE" "$path" "${range/-/,}")
			after=$(lines "$SHA" "$path" "${range/-/,}")
			[ "$before" = "$after" ] || printf '%s:%s names %s:%s\n  before: %s\n  now:    %s\n' "$doc" "$at" "$path" "$range" "$(head -n 1 <<< "$before")" "$(head -n 1 <<< "$after")" >> "$OUT"
		done
	done <<< "$changed"
done <<< "$refs"

[ -s "$OUT" ] || echo "No line number in the docs has another text after the change." >> "$OUT"
cat "$OUT"

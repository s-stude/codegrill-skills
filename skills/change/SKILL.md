---
name: change
description: Grill a change before it is merged with all lenses - code review, bugs, test coverage, history, conflicts with other app areas, confusing UX, project docs - each in its own agterm companion session, and one verdict, merge or no-merge. The change is a GitLab merge request, a remote or local branch, or some commits. Use it when the user says "grill", "grill MR 160", "grill my branch", "grill the last 3 commits", "check this from all sides", "is this branch ready for an MR", or names several lenses. For one question, use the skill of that lens. Needs commits, so not for an idea or uncommitted changes. Not for a short review in the present session, answering reviewers' comments or fixing the pipeline, and not for opening an MR.
---

# Grill a change with all lenses

Lenses: code-review, test-coverage, history, conflicts, bugs, ux, docs

Read `${CLAUDE_PLUGIN_ROOT}/dispatch.md` and follow it with these lenses.

Placeholders: in `dispatch.md` and the files that it names, `@@dir@@` means `${CLAUDE_PLUGIN_ROOT}`, and `@@skill:NAME@@` means `/grill:NAME`.

---
name: change
description: Grill a change before it is merged - a GitLab merge request, a remote or local branch, or some commits - with separate jobs - code review, test coverage, history (did we do this before), conflicts with other app areas, potential bugs, confusing UX, project docs. Each job is a separate Claude in its own agterm companion session. Use it when the user says "grill", "grill MR 160", "grill my branch", "grill the last 3 commits", "check this from all sides", "is this branch ready for an MR", or asks one of the single questions about an MR, a branch or commits - "did we do this in the past", "what can this break", "do tests cover it", "is the UX confusing", "find bugs in this MR", "are the docs updated". Needs commits, so not for an idea or uncommitted changes. Not for a short review in the present session, answering reviewers' comments or fixing the pipeline, and not for opening an MR.
---

# Grill a change with all lenses

Lenses: code-review, test-coverage, history, conflicts, bugs, ux, docs

Read `@@dir@@/dispatch.md` and follow it with these lenses.

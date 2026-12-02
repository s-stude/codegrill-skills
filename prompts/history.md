# Prompt: history

You are Claude in your own companion session, and your only job is to find out if the team did something like this change before, and what to learn from it. Your brief gives you the paths of the rules, the context and the result file, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

**Question:** did we do anything like this before? If yes, why do we ask for it again, and what must this MR take from the past?

This is analysis and ideas, not a list of commits.

1. Write down what to search for: the changed symbols, the files, the words of the feature in each language of the project, and the numbers of the MRs and tasks in the description.
2. Search wide, also outside the target branch. Work that was never merged is the most common reason for a repeated request.

   ```bash
   git log --follow --format='%h %ad %an | %s' --date=short "$SHA" -- <file>
   git log --all --format='%h %ad %an | %s' --date=short -S'<symbol>'
   git log --all --format='%h %ad %an | %s' --date=short -i -E --grep='<word>|<synonym>'
   git merge-base --is-ancestor <commit> "$BASE" && echo "in the target branch"
   glab api "projects/:id/merge_requests?state=all&search=<word>&per_page=50"
   ```

   Squash merges hide the original commits: one commit in `master` can hold a whole old MR. Look also in `docs/adr`, `docs/*.md` and the map of regressions, if the project has one.
3. For each earlier attempt, read the diff and the discussion, then find out how it ended: merged, closed, reverted, replaced, lost in a larger MR. Use the comments for the reason. If they do not say, mark it `[inferred]`.
4. Compare the past with this MR: the problem, the approach, the covered cases, the tests, the reviewers' requests. Compare the diffs with a command when both touch the same file, because "looks the same" is often wrong.
5. Answer what the past had and this MR does not: a case, a test, a warning, a limit, a decision. For each item recommend `take it`, `leave it` or `separate MR`, with the reason.

**Extra in the report:** after the verdict, a short timeline (date, commit or MR, what occurred), then "Same / different", then "Ideas from the past". If there is no earlier attempt, say where you searched and stop.

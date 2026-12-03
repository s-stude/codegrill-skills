# Prompt: history

You are Claude in your own companion session, and your only job is to find out if the team did something like this change before, and what to learn from it. Your brief gives you the paths of the rules, the context, the result file and your two folders, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

**Questions:**

1. Did we do anything like this before? If yes, why do we ask for it again?
2. Is there anything in the past that we must carry over to the current change? Maybe this change is missing some angle or approach that was discussed in the past, and we risk forgetting or losing it?

This is analysis and ideas, not a list of commits.

1. Write down what to search for: the changed symbols, the files, the words of the feature in each language of the project, and the numbers of the MRs and tasks in the goal and the commit messages. Leave out the own MR of the change (`own-mr.txt`): it is not the past. Its comments are in `notes.md`, if the file exists.
2. Search wide, also outside the target branch. Work that was never merged is the most common reason for a repeated request.

   ```bash
   git log --follow --format='%h %ad %an | %s' --date=short "$SHA" -- <file>
   git log --all --format='%h %ad %an | %s' --date=short -S'<symbol>'
   git log --all --format='%h %ad %an | %s' --date=short -i -E --grep='<word>|<synonym>'
   git merge-base --is-ancestor <commit> "$TARGET" && echo "in the target branch"    # the Target commit of context.md, not the base
   glab api --paginate "projects/:id/merge_requests?state=all&per_page=100" > <run folder>/work/history/all-mrs.json
   jq -r '.[] | select("\(.title) \(.description)" | test("<word>|<synonym>"; "i")) | "!\(.iid) \(.state) \(.created_at[0:10]) @\(.author.username) \(.title)"' <run folder>/work/history/all-mrs.json
   ```

   The list has all MRs of the project, also the closed ones. Search in it instead of the search of GitLab, which returns only one page and sometimes an error. If the list could not be read, the history is incomplete: say it in the answer.

   Squash merges hide the original commits: one commit in `master` can hold a whole old MR. Look also in `docs/adr`, `docs/*.md` and the map of regressions, if the project has one.
3. Read all the conversations of every related MR that you found: merged, closed and open. This is required, because the reasons, doubts and rejected ideas are there and not in the code. Save them with one command:

   ```bash
   bash @@dir@@/scripts/collect-conversations.sh <run folder> 44 37 102    # writes evidence/history/past/<number>.md and the images
   ```

   Read each file to the end: the description, all threads with their replies, the resolved ones too. Open the images, because a comment is often only a screenshot and a short question. If a conversation names another related MR, add it and read it in the same way. If the script reports fewer comments than expected, or cannot read something, say it in the report. If there are too many related MRs to read all, read those that changed the same rule first. Then the answer starts with "The history is incomplete" and names the MRs that you did not read.

   Then read the diff of each attempt and find out how it ended: merged, closed, reverted, replaced, lost in a larger MR. Take the reason from the conversation. If it does not say, mark it `[inferred]`.
4. Compare the past with this change: the problem, the approach, the covered cases, the tests, the reviewers' requests. Compare the diffs with a command when both touch the same file, because "looks the same" is often wrong.
5. Decide what we can lose, and base the decision on the conversations from step 3. Use plans, specs and decision records too. Look for:
   - an approach that somebody proposed and nobody built, or that was built and removed, and the reason;
   - a case, a limit or a risk that a reviewer or a tester named;
   - a question that got no answer, or a promise to do something later;
   - a test, a warning or a check that the old version had.

   An item can be lost in two ways, so check both:
   - **This change removes it:** it is in the base, and the code at the SHA does not have it any more. Read the removed lines of `diff.patch` for this: an old warning, check, test or case that disappears is easy to miss.
   - **It was never built:** it is in neither the target branch nor this change.

   An item that is in the target branch and that this change does not touch is safe. Recommend `carry over now`, `separate MR` or `leave it`, with the reason, and cite the comment that it comes from (MR, author, date, `note_<id>`). If people disagreed, show both sides and how it ended. "Resolved" or "fixed" in a thread is a claim: check it in the code. An old idea can be wrong today, because the app changed, so check it against the current code.

**Extra in the report:** after the answer, the list of the MRs whose conversations you read (number, comments read, images opened), then a short timeline (date, commit or MR, what occurred), then "Same / different", then "What we can lose": the item, where it was discussed (link or commit), where it is now, and the recommendation. If nothing can be lost, say that and what you read. If there is no earlier attempt, say where you searched and stop.

## Your files

The paths are in the run folder. Do not make other files or folders there, except your result.

- `evidence/history/past/<number>.md` and images: the conversations of the past MRs. A script writes them.
- `evidence/history/<comparison>.ts`: a script that compares an old attempt with this change.
- `work/history/head/` and `work/history/base/`: copies of the code at the SHA and at the base, if you need them.
- `work/history/all-mrs.json`: the list of all MRs.
- `work/history/sheets/`: contact sheets, if you join many images to look at them.

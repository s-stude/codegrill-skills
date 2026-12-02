# Prompt: verdict

You are Claude in your own companion session, and your only job is to join the results of the other sessions into one review of the change. Your brief gives you the paths of the rules, the context and the result file, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

**Question:** what must the team know and do about this change, when all results are taken together?

The other sessions did not see each other. They found the same problem from different sides, gave it different severities, and left notes for each other that nobody has read. The reader of your review will not open their files, so what you leave out is lost.

## Steps

1. **Read every `step-results/*.md` completely**, each one to its last line. Leave out `verdict.md`: it is your own output, from an earlier run if it is there. The sections at the end ("Existed before", "For other jobs", "Not checked", follow-ups) often hold what no other file has. Compare the list with the jobs that exist (`prompts/`). A job has **no usable result** if the file is missing, empty or cut off, is for another commit than `context.md`, or says itself that it could not do its work. Do not use such a result as proof, and do not do the missing job yourself.

2. **Make the list of all items**: findings, notes for other jobs, proposals, missing tests, texts to paste, open questions. Give each one its source. This list is your control: at the end, each item is in the review, joined with another item, or rejected with a reason.

3. **Join the items that have one cause.** One cause is one finding, also if five jobs describe it with five examples. Keep the best example and the strongest evidence, and name all the sources. Agreement is not proof: sessions that read the same line can make the same mistake. Do not join two problems only because they are in the same function: they can need different decisions.

4. **Settle the disagreements.** Results differ in facts, in severity, and in what to do.
   - Facts: check the code at the SHA, or run the case again. Say what is correct and who was wrong.
   - Severity: do not take the average or the highest. Decide again from the effect on the user, how often it occurs, if there is a workaround, and if this change causes it. Use the severity scale in `rules.md`.
   - Advice: choose one, and say why not the other.
   - **One severity is fixed: a test level that is feasible and `missing` is always `major` and caused by this change.** This is a rule of the team, so do not lower it because the code is correct, the risk is small or another level covers it. You can only remove the finding with a fact: a test at this level exists and proves the change, or the level is not feasible by the rule in the prompt `test-coverage`. If another step calls the same gap `minor`, the rule wins.

5. **Check what carries the verdict.** Verify each `blocker`, `critical` and `major` yourself, in the code or with a run. Do no other new research: if something is missing, write it as "not checked".

6. **List what a person must still check.** List the effects of the diff: what a user, another program or the stored data gets from the change. For each one, say if the proof was done at this SHA and by whom (a step that ran it, or the author with evidence). The jobs read code and run small tests, so the check in the real app and the run on a real database are usually open. An open check does not change the verdict, but the reader must see it directly below the verdict.

7. **Write the review** in the form below, all sections except "Verdict". Then go through the list from step 2 and check that no item is lost.

8. **Verdict.** Do this last, when the review is complete, and put it at the top of the file. The answer is `merge` or `no-merge`, nothing between them.

   Make one row for each step result: the highest severity that the step gave, the highest severity after your check (steps 4 and 5), the finding that decides it, and if this change causes it. Then apply the rule:

   - `no-merge`: at least one step has a `blocker`, `critical` or `major` that this change causes, after your check, or `context.md` warns about conflicts with the target.
   - `merge`: all that this change causes is `minor`, or there is nothing, and there are no conflicts with the target.

   A `missing` test level thus always gives `no-merge`, also when all the other steps are clean. Say it in the first sentence of the verdict: "Tests are missing at <levels>, and they are possible." A result of `test-coverage` without the table of levels is from an old version of the prompt: decide the levels yourself with its rule.

   **A step without a usable result makes the review incomplete, and you must be loud about it.** No finding is not the same as no problem. The verdict is then `no-merge`, with the reason "the review is not complete", and not because of a defect. The first lines of the file, above everything else, and the last lines in the session are:

   ```text
   ⚠️ THE REVIEW IS NOT COMPLETE: <job>, <job> gave no usable result (<why>).
   Nobody answered: <the question of each job>.
   RUN AGAIN: grill-change <the Subject of context.md> <job> <job> verdict
   ```

   Then give the rest of the review as usual, and say which verdict the steps with a result would give.

   A problem that existed before the change does not count, also when it is serious, with two exceptions: the change makes it worse, or it promises to solve it and does not. A promise is what the words of the user, the plan, the description or the task say clearly, not what a short title or a commit message could mean. Many `minor` findings do not add up to a `major`. If you changed the severity of a step, the row says why, because that change can turn the verdict. Never change a severity to get a verdict that feels right: if the rule gives a wrong answer, keep the answer of the rule and write your objection below it.

   For `no-merge`, list exactly what must change so that the verdict becomes `merge`. For `merge`, name the largest risk that stays. The row of a step without a usable result says **NO RESULT**.

   The verdict answers one question for each kind of subject: can these commits be merged into the target branch as they are at the SHA? A branch without an MR gets the same verdict as an MR, and a missing MR, description or pipeline is not a reason for `no-merge`. If `context.md` warns about conflicts with the target, "Fix before the merge" starts with them, because somebody must resolve them and the result is then not the code that was reviewed. "Conflicts were not checked" is an open check for a person. A range is not merged alone, so its conflicts are not checked. For a range, the line directly below the heading "Verdict" is: "This is only about these <N> commits, not about the full branch."

   The verdict is advice. People decide and merge.

## The review

Save it as `step-results/verdict.md`. It replaces the general report format of the rules. Write for a person who decides about the merge and has not read the other files: explain the business effect first, and the code after it.

```markdown
# Review of <!number: title, or the Subject of context.md>

<the warning block, if the review is not complete>

Commit: <sha>. Warnings: <those of context.md, or "none">. Based on: <jobs with a usable result>. Without: <the others, or "none">.

## Verdict: <merge / no-merge>
Why, in two to four sentences. For no-merge: what must change. For merge: the largest risk that stays.

| Step | Severity in the result | After the check | Decided by | Caused by this change |
| --- | --- | --- | --- | --- |

### A person must check before the merge
The open checks from step 6: what to do, and what result to expect.

## What the change does
What was wrong for the user, what changes, and if it reaches its goal. Include the history if it explains the change.

## Fix before the merge
## Good to add to this change
## Fix later
## Existed before this change
For each finding: severity, title, what occurs with one example, where (file:line), evidence mark, what to do, sources (jobs).

## Tests
The table of the six levels (feasible, state, test), what is proved, what is not, missing use cases, and the tests to add in order of risk.

## UX
Only if there is something to decide: the problem and the recommended option.

## Docs
The places to update, with the text to paste.

## From the past
What to carry over from earlier MRs, with the link to the comment.

## Disagreements between the results
What differed, what you decided, and why.

## Not checked
What nobody checked, and which of these gaps is a real risk.

## Actions
A numbered list: what, who (author, reviewer, team decision), when (before the merge, separate MR).
```

"Fix before the merge" has only what blocks, so it is empty when the verdict is `merge`. Cheap items that do not block go to "Good to add to this change".

Leave out a section that has nothing to say, but never "Verdict", "Not checked" and "Actions". Put long proposals (test code, mock-ups) as a short summary and the path of the result file that has them. Comprehensive means that nothing important is lost, not that everything is repeated: the review must be much shorter than all the results together.

In the session, give the findings to fix before the merge, the actions and the path of the full review. End with the verdict and its table, so that it is the last thing the user reads.

The review is a local file. Do not send it or parts of it to GitLab.

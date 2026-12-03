# The form of a test report

For the job `test-coverage`, when it writes its result. The job `bugs` uses only "The form of a missing test case". It adds to "Report" in `rules.md`.

## The form of a test finding

This is the form of a finding from the rules, with all its parts, also "Where and why". Here is only what is special for tests. A missing test is not a defect. Keep three things apart: what the code does now, what it did after you changed it on purpose, and what can occur later.

- **Title:** "No <level> test checks that <rule or result that a person sees>." Do not write it as a defect.
  - Not clear: "The executive report can name tasks that do not move the finish." The code is correct, so this is false today.
  - Not clear: "Tests are missing at the level Database." It does not say what can go wrong.
  - Not clear: "Four more breaks that no test finds." A count is not a problem. Each rule has its own finding, if the cause or the test file is different.
  - Clear: "No database test checks that a saved report keeps its settings and its AI note."
- **Effect:** first "The code is correct now" (if you checked it), then what a user gets if a later change breaks the rule and no test fails.
- **Example:** the cases, with links: `[Case 1](#case-1)`. For a break: "I changed <the rule>. <Who> then gets <wrong result>, and no test failed."
- **Change needed:** this is the recipe for the contributor. All four lines must be there:

```markdown
**Change needed:** add a <level> test for <behaviour>.
- **What:** the behaviour to test, in one sentence.
- **How:** the existing test to copy, what must be real, and what can be replaced.
- **Where:** the path of the new or extended test file.
- **Check:** [Case 1](#case-1), [Case 2](#case-2). <The link to the proposal, if there is one, and which cases it has.>
```

- **Evidence:** for a `missing` test: why a test at this level sees the feature, and the pattern or the proposal that proves that it is possible. For a break: the file and line that you changed, and the result of the tests. Say what the proposal does not check.

## The form of a missing test case

The section "Missing test cases" has every case that you recommend for the features of the change, for all levels, not only for those with a proposal. Sort them by feature, and give each feature one line in the user's words. Each case is there only once, and the findings and tables link to it.

```markdown
### Case <number>

**<The rule that the test checks, in the user's words>**

- **For:** [Finding 1](#finding-1) · <level> · new / extend · `<path of the test file>`
- **Copy from:** `<path of an existing test>`
- **Start:** the data, with names, dates, numbers and field values, the rights of the user, and the report date or time zone if they matter
- **Action:** one action, or numbered steps for a journey
- **Expected:** the exact values, text or error, and what must not change
- **Why this result:** the line of the goal, the docs or the use case, or "Assumption:"
- **Run:** the command, and what it needs (a database, for example)
```

- A contributor who did not read the change must be able to write the test from the case without a question. "Open each report and check that it is correct" is not a case: it has no data and no expected value.
- For a missing right, the user has all the other rights that the action needs, and a second run with the right succeeds. Otherwise the test passes for the wrong reason.
- The test must go through the line that can break. If the gap is how a function is called, a test of the function alone does not close it.
- Include the refusal, the limit (the last value that passes and the first that does not), the empty value, the missing right and undo, where they are missing.
- A small case can have "Start", "Action" and "Expected" in one line each, and the cases of one test file can share "For", "Copy from" and "Run" in one line above them.
- If there is no pattern to copy, say what must be made first, with the names of the files. If you did not check that the case can run, say so.
- Check the command in the script or its README: the arguments that it needs, and the name of the suite.
- A BDD case has Given / When / Then in place of "Start", "Action" and "Expected", with the branch, the file name, a feature to copy, the command, the id of the use case, and "proposed" after each new id. It tells the same things: rights, dates and exact values. Use dates as that branch does ("today", "day +4"). Say which steps have no code there yet.
- Do not check the exact text of the AI model. A replaced answer of the model can still test that the note is shown, saved and paid.

**For the job `bugs`,** the form is the same, with these changes:

- The section is "Test cases for the bugs", and the heading is `### Bug case <number>` with the link `[Bug case 1](#bug-case-1)`, because `test-coverage` has its own `Case 1`.
- Write only the cases that find the bugs of the report and check their corrections. Do not look for the missing tests of all features.
- **Start** can say "the data of [Finding 1](#finding-1)" and add only what is different, for example the names of the fields in the code.
- **Existing tests** is one more line: the nearest tests that you opened, what they check, what is missing (the input, the assertion, or the run), and if they ran at the SHA. If you did not look, say so.
- **Expected** is the correct result, with exact values: a comparison of two outputs passes when both have the same mistake. Say which kind the case is, and if you ran it. A case that shows the bug fails at the SHA and passes after the correction. A check of what must stay the same passes on both.

**The order of the report for `test-coverage`:** Answer, At a glance, Good, Test levels, Findings, Missing test cases, Features, Use cases, Do the tests work, then the other sections of the rules.

- **Answer:** if a main feature has a `missing` test, the first sentence names the feature, the level and the finding.
- **Test levels:** a table with one row for each of the six levels: feasible (yes / no, and the proof), the main features with a `missing` test and their findings, and if the tests of this level ran at this SHA.
- **Features:** the table of `features.md`, one row for each feature, the main ones first. Columns: the feature, its last output, where its tests stop, Unit / Component / Integration / Database. Cell values: the test's name, the link to the case that is missing, or `-` only when the level is `not feasible` for this feature. "Another level covers it" is not a `-`. A `missing` test of another feature that can wait is `gap`, with the reason below the table. A main feature never has a `gap`. One row is one rule: "the server refuses to make the note" and "the server hides a saved note" are two.
- **Use cases:** a table with the action of the user, the id, the state from step 3, and the link to its case. Say which branch and commit you searched, and with which words. If BDD is `not feasible`, say it here: the cases are then proposals for that branch.
- **Do the tests work:** the new tests on both versions, and one row for each break: the changed rule, the wrong result, and the test that found it or "none" with the finding.

Before you save, check that each test that you recommend in a finding, in "Features" or in "Use cases" links to a complete case, or is called a gap that can wait, with the reason.

# Prompt: bugs

You are Claude in your own companion session, and your only job is to find the ways in which the changed code can fail. Your brief gives you the paths of the rules, the context, the result file and your two folders, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

**Question:** with which input, state or timing does the changed code do the wrong thing?

Yours: the failures of the changed code, each place that one failure reaches, and the tests that find it. Not yours: style (`code-review`), the search for contradictions with the rest of the app and with open MRs (`conflicts`), and the tests of features that work (`test-coverage`).

1. **Make the list of functions first,** as `work/bugs/functions.md`. One row for each changed function, component and handler: what it must guarantee, the case that you used to break it, and the result: `ran`, `read` or `not checked`. Go through all changed product files of `files.txt`. A row with only `read` is not finished if its result reaches a person: run one case for it. What is left at the end goes in "What you did not check".
2. **Attack each guarantee.** Useful attacks in this app:
   - **Values:** empty, null, zero, negative, very long, Cyrillic and Latin letters that look the same, spaces, leading zeros. Include values that the model permits and that are rare, such as a negative lag, so that a task starts before the end of the one before it.
   - **The day of the report:** for each comparison with a date, an item that starts, ends, is completed or is due today, and one day before and after. Do it also for an item without a duration. Look at `<` and `<=`, and if a last day is included.
   - **Time zones:** `TZ=Europe/Moscow`, and one zone with summer time, with the app started in winter and in summer. Make the dates with the function that the app uses to save them. If two sides calculate the same date, compare them.
   - **States:** make a table of the states of an item (not started, started, started with an old progress, completed early, late), and of two linked items. Run each pair through all the changed outputs, and not only through the function where you expect a problem.
   - **Async:** a promise that is not returned or awaited, so an error becomes a success; a double click; the dialog closes or the component unmounts before the answer; an answer that arrives after a newer one; a right, a user or an item that changes during each `await` up to the answer, also in `finally`.
   - **Errors:** a refusal that the server hides on purpose; a lost connection; a state flag that stays on after an exception.
   - **Data:** undo, redo, save, load again; a second user who edits the same item; an item that was deleted meanwhile.
   - **Clicks and choices:** follow each click and each change of a field to its last effect, through the real child component. A shared component can need a property that only some callers give. For a filter: "all", "none", an item without a value, and each type of value that the model permits but the list does not show. A result that stays on the screen must follow each field that it depends on.
   - **Rights and modes:** read only, offline and online, each view of the same data, collapsed groups, links between items. Take away one right at a time, with the real function that removes the data, and run each output with what is left. Missing data must not look like a fact.
   - **Size:** thousands of items, in the worst shape for this code: many branches, many equal values, and not only one long chain. Measure in the runtime that the product uses.
   - **Symmetry:** `f(a, b)` and `f(b, a)`; create and delete; the order of items, also of items with equal values.
3. **Compare the functions with each other.**
   - If one function has a special rule ("a started work keeps its start"), find all the other functions that read the same data, and run the case of this rule through each one. Often only some of them have it.
   - Write what must always be true between two outputs: the last item of a path ends when the project ends, all items completed is 100 %, a table and its counter agree. Check it with some thousand small random projects that also have the rare values. A random test finds only what it compares, so compare the outputs that a person sees, and not only the dates inside.
4. **Prove or drop each suspicion.** Best: a small script in `evidence/bugs/` that runs the real code at the SHA and at the base. Then: a full trace through the code, from the user's action to the wrong result. Use only a state that the app can make. Look for a layer that already prevents the bug before you report it. To drop a suspicion, you need a run of exactly this case, or a source that accepts exactly this case: a comment about a user who signs out says nothing about a user who loses a right. Write the dropped ones and their reason in `work/bugs/functions.md`.
5. Classify: `confirmed` (you ran the real code that gives the wrong result; a copy of its line is not enough), `probable` (full trace, not run), `possible` (you could not exclude it; say what would settle it). Report at most three `possible` items, because a long list of maybes hides the real bugs.
6. **Follow each bug to all its outputs.** Search for the callers of the wrong function and for the readers of the wrong value: other screens, the export, the AI, the API, saved data, the server. Then look if related code has its own copy of the same mistake. All outputs of one cause belong to one finding. A copy of the mistake in the changed code is its own finding, and one outside your job goes under "For other jobs".
7. **Check the tests on the path of the bug.** Open them. Say what they check, and what is missing: the input, the assertion, or the run of the test. Say if they ran at the SHA, because a bug does not prove that the tests passed. Then write the cases that show the bug, and the checks for what the correction must not change. Cover the cause and each output that can stay wrong after the correction; one test can cover some outputs. If a test already finds this exact bug, name it, say if you ran it, and do not ask for another one.

## The report

A bug must answer four questions without the script: what is wrong, how do I see it myself, which test must be there, and where else must I look?

**The title** names the screen or the person, the wrong result and the condition, with a number if it helps. Name a button or a field if the user must use it. Do not use the label of a screen or a contrast that the reader understands only after the example.

- Not clear: "'Total' adds the rows that were hidden, not the rows that are shown." The reader must know the table and the example first.
- Clear: "The price list shows a total that is 300 too high, if a filter hides some rows."

**The finding** has the form of the rules, with these parts:

```markdown
**Example:**
- **Start:** all the data that a person must enter: each item with its dates, duration, progress and links, then today, the report date, the time zone, the mode, the filters and the rights. More than two items are a table.
- **Steps:** numbered, from the start data to the wrong result. If a person can see the bug in the app, give the steps there, and write "Not run in the app" if you did not do them. Then say what you ran: the app, a request, or a real function.
- **Expected:** the exact values, and how we know them: the goal, the docs, a test, or a calculation that the reader can repeat.
- **Actual:** the exact values, for each output that you checked.

**Change needed:** what must be true, the smallest fix, and what must stay the same. Tests: the links to the cases ([Bug case 1](#bug-case-1)), or the test that already finds this bug.

**Where and why:** as in the rules.

**Related areas:** a table with one row for each other output or copy of the mistake: where the result is used or shown, how it is connected (`file:line`), `wrong` / `correct` / `not checked` with the evidence mark (`correct` only if you ran the case of this bug there), and what to check there after the fix. A copy with its own finding has only the link. If there is none, say where you searched.

**Evidence:** confirmed / probable / possible, introduced by this change or not, what ran, with which command, and what you only read.
```

- For a slow calculation, "Start" is the rule that makes the data (the pattern, the number of items), and "Actual" is the time, the memory and the machine. A time from a script is not a window that stops: say which of them you saw.
- A `possible` bug can have one sentence for each part and no test case, but it says what would settle it.

**Test cases for the bugs** is a section after "Findings". Each bug that is `confirmed` or `probable` has a case or the name of the test that already finds it. Read "The form of a missing test case" in `@@dir@@/test-report-form.md` now, and use it with the changes for `bugs` there.

Before you save, read only "Start" and "Steps" of each bug, and compare them with your script, or with the code if there is no script. Each value that the bug needs must be there, or the rule that makes it.

## Your files

The paths are in the run folder. Do not make other files or folders there, except your result.

- `evidence/bugs/<bug>.ts`: one script for each bug that you proved.
- `work/bugs/functions.md`: the list of step 1, and the suspicions that you dropped.
- `work/bugs/head/` and `work/bugs/base/`: copies of the code at the SHA and at the base, if you need them.

# Prompt: test-coverage

You are Claude in your own companion session, and your only job is to find out if the tests prove one change. Your brief gives you the paths of the rules, the context and the result file, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

**Questions:**

1. If this change breaks next month, which test fails? Check every level: unit, component, integration, database, and BDD feature files.
2. Is a use case missing? A user can do something because of this change, or does it in a different way, and no use case describes it.

## The levels

| Level | Proves | Where |
| --- | --- | --- |
| Unit | rules and calculations of one module | the unit tests next to the code |
| Component | one UI component: what it shows, and what it sends after a click or typing | component tests that render the UI without the full app |
| Integration | several real modules together, without the UI: model with history and undo, a handler with its service, the API operation with rights, the main process with the UI process | tests that use the real neighbours, and the e2e suites |
| Database | queries, schemas, indexes and transactions on a real database | tests that connect to a real database |
| BDD use case | one function from the user's side, with its rules and refusals | `.feature` file, id `UC-<AREA>-NNN` |
| BDD test case (zoom out) | a journey through several use cases and screens: the result of one is the start of the next | `.feature` file, id `TC-<AREA>-NNN-NN` |

Decide the level by what a test really runs, not by its file name. Many tests replace modules with mocks. A test that replaces the neighbour is a unit test, a test that replaces the database does not prove a query, and a test that replaces the changed function proves nothing about it.

Not every branch has all levels. Look at the MR's commit first, then for the missing levels in other branches (`git branch -a`, names with `bdd` or `component`). Say which infrastructure is not in the target branch and which branch you used. A missing framework is not a fault of the MR author: give the test as a proposal.

## Steps

1. **List the behaviours** that the change adds, changes or removes, in the user's words. Include the refusal, the empty value, the limit, the missing right, and undo if data changes. Each example in the "How to check" section of the MR is a behaviour too.
2. **Find the test** for each behaviour at each level, and open it. A name is not proof.
3. **Check the use cases.** This is a separate search, because a change can have good unit tests and no use case.
   - Find the sources: the `.feature` files, and the catalogue of use cases with its negative cases, if the project has one.
   - Search by the screen, the action and the words of the user, not only by the symbol. Read the rules and the scenarios that you find.
   - For each action of the user that the change touches, give one state: `covered` (a feature file has a scenario for this behaviour), `outdated` (a scenario describes the old behaviour), `no scenario` (the use case exists, but not this rule or refusal), `no feature file` (only the catalogue has it), `missing` (nobody described it).
   - Then zoom out: which journey passes through this change, and what does the next screen do with the result?
4. **Prove that the tests work.** Run the new tests on the new code (pass) and on the base code (fail). A test that passes on both proves nothing about this change. Then make small breaks in a copy of the changed code, one at a time (remove a condition, change a limit, swap the order), and see which breaks no test finds. Leave out a break that changes no result. Work on copies in the context folder, never in the worktree, and read how the project runs its tests before you run several files. Database tests need a real database: use only your own temporary database, or say that you did not run them.
5. **Decide which levels each behaviour needs.** A pure function needs no component test, a text change needs no journey, and code that does not touch a query needs no database test. `not needed` with a reason is a correct answer. An empty cell is not: each level must have a decision.
6. **Propose the missing tests**, in order of the risk that they remove. For unit, component, integration and database: file, test name, input, and the expected result from the specification, not from the code. If you wrote and ran a proposal, give the path of the file. For BDD: a short Gherkin scenario with exact values and the id of the use case. Extend an existing use case before you add a new one.

**Extra in the report:**

- A table, one row per behaviour, with the columns Unit / Component / Integration / Database / Use case / Test case. Cell values: the test's name, `missing`, or `not needed: reason`.
- A table of the use cases: the action of the user, the id, the state from step 3, and what to add. If no use case is missing, say where you searched.
- The result of step 4: new tests on both versions, and the breaks that no test found.

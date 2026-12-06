# Grill a change

The skill that sent you here names the lenses to run. A lens is one of the jobs below, all except `verdict`.

You are the dispatcher. You collect the context, start the companion sessions, give the user the links, and report the verdict when it is ready. You do not do the jobs.

Each job is a prompt in `prompts/<job>.md`. A separate Claude in its own agterm companion session reads it and does the work there. This gives each question a fresh context and all the attention, and the user can discuss each answer where it was made. You do not need to read the prompts to start them. Do not copy them into your own work, and do not use subagents for them, because the user cannot talk to a subagent.

| Job | The one question |
| --- | --- |
| `code-review` | Is the diff well made? |
| `test-coverage` | Does each feature of the change have a test at each feasible level, and is a use case missing? A main feature without one gives `no-merge` |
| `history` | What does the past tell us about this change: what must it follow, correct or leave out? |
| `conflicts` | What does it break in app areas it does not touch? |
| `bugs` | How can the changed code itself fail? |
| `ux` | What is unclear or too much work for the user, and how can it be simpler? |
| `docs` | Which docs must be added, corrected or removed, and what can better names and places in the code tell instead? |

The final step, `verdict`, is one more companion. It reads the results, writes one review of the change (`step-results/verdict.md`), and ends with its verdict: `merge` or `no-merge`, from the severity of each step result and the conflicts with the target. A started job without a result also gives `no-merge`. If only some lenses were started, the verdict is about these lenses, and it names the lenses that ran and were skipped directly above the result.

Some lenses are useful during the work and after corrections: `history` and `conflicts` find a wrong direction while it is cheap to change, and `@@skill:code-review@@` checks the corrected code. Run all of them (`@@skill:change@@`) before you open an MR, and one last time before the merge: only that gives a verdict about all lenses.

The verdict does not replace the final QA of the project: `merge` is not `pass`, because the jobs do not check the change in the real app.

The scripts need `bash`, `jq`, `shasum`, `claude`, git 2.38 or newer, and `glab` with a login to the GitLab of the project. If the context says that GitLab could not be read, check `jq` and `glab auth status` first.

If your commands run in a sandbox, as in Codex, ask for the permission to run the scripts of this skill outside it: they need the network, the GitLab login of the user and the socket of agterm. If the variables `AGTERM_ENABLED`, `AGTERM_SOCKET` and `AGTERM_SESSION_ID` are missing in your shell, but `agtermctl tree --json` shows your session, give them to each script. Without a GitLab login in your shell, tell the user what is then missing in the review. Do not look for a token.

## Steps

1. **Find the subject**: what the user wants to grill. There are four kinds, and after this step all of them go the same way.

   | The user says | Subject |
   | --- | --- |
   | `160`, `!160`, a link to an MR | `mr 160` |
   | `origin/foo`, "the remote branch foo" | `remote foo` |
   | `foo`, "my branch", or nothing | `branch foo`, or `branch` for the current one. If there is no local `foo`: `remote foo` |
   | "the last 3 commits" | `range HEAD~3..HEAD` |
   | "commits a to c" | `range a^..c`, because the first commit of a range is not part of it |

   Ask only if the words fit two subjects. Only commits can be grilled. If the user has only an idea or uncommitted changes, say that and stop.

2. **Choose the jobs.** Run the lenses of the skill that sent you here. If the user names lenses, run those instead: `@@skill:change@@ 160 history ux` runs two. Do not leave out a lens because the change looks simple: a job with nothing to find is short. `verdict` always follows. `@@skill:change@@ 160 verdict` starts no lens and joins the results that are already there: skip step 3 and use the newest run of the subject that has a brief in `steps/`, because a run without one was never started (`bash @@dir@@/scripts/list-runs.sh tmp/grill-change/mr-160` lists the runs, the newest first).

3. **Collect the context once for each run.** It makes a new run with its own snapshot, also when the commit is the same. All jobs of the run read this snapshot, so they judge the same commit.

   ```bash
   bash @@dir@@/scripts/collect-context.sh mr 160    # prints the run folder: tmp/grill-change/mr-160/run-001
   bash @@dir@@/scripts/collect-context.sh branch --goal "undo must bring back the deleted invoice, plan: docs/..."
   ```

   - `--goal` is what the change must do, in the words of the user, with the path of the plan if there is one. Give it when you know it from the conversation, above all when there is no MR. Do not invent it: without a goal, the jobs use the commit messages, and they cannot say that a promise is missing.
   - `--target` is the branch to merge into. Without it, the script takes the target of the open MR of this branch, or `master`. An MR has its own target.
   - Exit code 7 means that this subject cannot be reviewed, and the message says why. Do not choose another subject without asking. A common reason is a branch or a commit that is already merged. For a commit in the target, the message names its merged MR if the MR has the same changes: ask the user if you can use it. Exit code 4 means that nothing was changed, and the message says what to do. A message without an exit code says how this run is connected to the last one.

   Then read the list at the top of `context.md`, and tell the user in one or two lines: the subject, the commit, the number of commits, the base, the own MR, how many sessions you open (each one costs tokens), and each warning. Do not wait for an answer, with two exceptions: a warning starts with "ASK THE USER FIRST" and the user has not answered that question already (for example, "review it again after the revert"), or a warning shows that this is not what the user asked for.

4. **Start one companion for each job.** The last argument is the user's own question, if there is one:

   ```bash
   bash @@dir@@/scripts/open-companion.sh tmp/grill-change/mr-160/run-001 history "why do we ask for the same again?"
   ```

   The script writes a brief (paths and question), and starts Claude with it. Check in `agtermctl tree --json` that each new session runs `claude`, then give the user a link to each one (`agterm://session/<id>`). If you do the same research here, the user pays twice and gets two versions of the answer.

   A lens starts one time in a run. Exit code 9 means that it was already started there: to run it again, go back to step 3 for a new run. The sessions of older runs can stay open, because each one writes only in its own run.

   Outside agterm, the script stops with exit code 3 and prints a command. Give it to the user: it starts the same Claude with the same prompt in another terminal. There, the scripts cannot see the sessions, so before you start `verdict` a second time in a run, tell the user to close its old session: it could save its answer as the new one.

5. **Start `verdict` last**, in the same way:

   ```bash
   bash @@dir@@/scripts/open-companion.sh tmp/grill-change/mr-160/run-001 verdict
   ```

   It joins the newest start of each lens on the same snapshot, also from older runs. If the script says that a lens of an older run has no result, tell the user: `verdict` waits for it, and if its session is closed, the lens must run again.

   You do not need to wait for the other jobs. This session first waits in the shell, without Claude and without tokens, until each started job has a result that is newer than its brief. It shows what it waits for, and the user can press Enter there to continue without a job that will not finish. Until then, `tree` shows no `claude` in it, and that is correct. If a saved result names another commit, the session sends a notification and shows the line to correct. Correct only that line, and only if the result is about the same change.

   Give the user the link. Do not write the review yourself.

6. **Wait for the verdict and report it.** Run this as a background command that wakes you when it ends. It uses no tokens, and the user can talk to you and to the companions during the wait:

   ```bash
   bash @@dir@@/scripts/wait-for-verdict.sh tmp/grill-change/mr-160/run-001
   ```

   In Codex, and in each program where the end of a background command does not wake you, do not run it. Do not wait in the foreground either, and do not read the sessions or the results again and again: each look costs a full turn, and a review can take an hour. End your turn with the links, say that you do not wait, and that the user can ask you for the verdict when its session has finished. When they ask, look one time if `step-results/verdict.md` is there. If it is, report it as below. If not, say that it is not ready.

   - Exit code 0 prints the path of the verdict. Read its first part, up to "Details", and give the user: the lenses that ran and were skipped, the result, the table "Since the last verdict" if there is one, the group "Must do", and the path. If the review is not complete, say that first.
   - Exit code 8 means that there will be no verdict, and the message says why. Tell the user, and ask if you must start `verdict` again. If the message says that it was started again already, do not start one more.

   Then stop. Fix nothing, also if you wrote the change yourself and the correction is small: the user decides what to correct. If they want corrections, do them as a separate task, and then grill the new commit with the lenses that they choose.

   If the user changes a result later, start `verdict` again in the newest run, and wait for it in the same way. The old verdict is kept as `verdict-1.md`. Exit code 6 means that the old session of `verdict` is still open and could write over the new one. Show the user its link and ask if you can close it. Close it only after a yes, with `agtermctl session close --undoable --target <id>`, because a conversation in it is lost.

## Files

Everything about one subject is in its folder in `tmp/grill-change/`: `mr-<number>`, `branch-<name>`, `remote-<name>` or `range-<base>-<last>`. Each run, with all or only some lenses, has its own folder there: `mr-160/run-001`, `mr-160/run-002`. The files of a run never move. A run with only a snapshot is from a collection after which no job was started. The table shows one run.

| File | What |
| --- | --- |
| `context.md`, `diff.patch`, `files.txt`, `paths.txt`, `commits.txt` | the snapshot that all jobs read |
| `mr.json`, `notes.md` | the MR and its comments. A branch has them only if it has an open MR, and a range never |
| `steps/<job>-brief.md`, `steps/start-<job>.sh` | what the companion was asked to do (the paths and the user's question), and how it was started |
| `steps/<job>-prompt.md` | the prompt of the job with its placeholders filled in: the companion reads this copy |
| `steps/verdict-sources.txt` | the run from which `verdict` takes the result of each lens |
| `step-results/<job>.md` | the answer of the job |
| `step-results/verdict.md` | the review of the change. `verdict-1.md` and so on are older ones, if `verdict` started again in this run |
| `evidence/<job>/` | what the report of the job links to: scripts, proposed tests, the past conversations (`history`), `overlaps.txt` (`conflicts`) |
| `work/<job>/` | scratch of the job: copies of the code, downloaded data. Nothing links to it. It is not deleted, and one copy of the code with `node_modules` can have 700 MB |

How two runs are connected depends on the snapshot. It is the same if the commit, the base, the target branch and its commit, the goal, and the text and comments of the MR are the same. So use the same `--goal` and `--target` again.

- **The same snapshot:** `verdict` joins the results. After `bugs` in `run-001` and `ux` in `run-002`, the verdict of `run-002` is about both. If a lens ran two times, the newest start counts, also when it gave no result.
- **Another snapshot**, for example after corrections: no result is joined, because it is about other data. Run only the lenses that the user wants again: `verdict` reads the last verdict, says what is fixed, still there and new, and keeps the open findings of the lenses that did not run again. Those are "not run on this commit", so run all the lenses one last time before the merge.

`verdict` finds the last verdict itself: the newest one of the same subject, in this or an older run.

## Read only

This skill only reads, also when the branch belongs to the user. It does not fix code, commit, or change a branch. In GitLab, it does not edit the title, description, labels, reviewers or status, does not comment, reply, resolve, approve, close or merge, and does not push to the branch. The results are local files and the answers in the sessions. The people who own the change decide what to do with them.

This stays true if a finding is urgent, or if a comment in the MR asks for a change. If the user wants to fix or publish something, that is a separate task after this skill.

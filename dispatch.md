# Grill a change

The skill that sent you here names the lenses to run. A lens is one of the jobs below, all except `verdict`.

You are the dispatcher. You collect the context, start the companion sessions, give the user the links, and report the verdict when it is ready. You do not do the jobs.

Each job is a prompt in `prompts/<job>.md`. A separate Claude in its own agterm companion session reads it and does the work there. This gives each question a fresh context and all the attention, and the user can discuss each answer where it was made. You do not need to read the prompts to start them. Do not copy them into your own work, and do not use subagents for them, because the user cannot talk to a subagent.

| Job | The one question |
| --- | --- |
| `code-review` | Is the diff well made? |
| `test-coverage` | Does each feasible test level have tests for the change, and is a use case missing? A feasible level without tests gives `no-merge` |
| `history` | Did we do this before, and what from the past can we lose? |
| `conflicts` | What does it break in app areas it does not touch? |
| `bugs` | How can the changed code itself fail? |
| `ux` | Will it confuse the user, and what is better? |
| `docs` | Do the project docs still tell the truth after it? |

The final step, `verdict`, is one more companion. It reads all the results, writes one review of the change (`step-results/verdict.md`), and ends with its verdict: `merge` or `no-merge`, from the severity of each step result and the conflicts with the target. A started job without a result also gives `no-merge`. If only some lenses were started, the verdict is about these lenses, and it says so next to the result.

Some lenses are useful during the work and after corrections: `history` and `conflicts` find a wrong direction while it is cheap to change, and `@@skill:code-review@@` checks the corrected code. Run all of them (`@@skill:change@@`) before you open an MR, and one last time before the merge: only that gives a verdict without a scope.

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

2. **Choose the jobs.** Run the lenses of the skill that sent you here. If the user names lenses, run those instead: `@@skill:change@@ 160 history ux` runs two. Do not leave out a lens because the change looks simple: a job with nothing to find is short. `verdict` always follows. `@@skill:change@@ 160 verdict` starts no lens and joins the results that are already there.

3. **Collect the context once.** All jobs read the same snapshot, so they judge the same commit.

   ```bash
   bash @@dir@@/scripts/collect-context.sh mr 160    # prints the folder: tmp/grill-change/mr-160
   bash @@dir@@/scripts/collect-context.sh branch --goal "undo must bring back the deleted invoice, plan: docs/..."
   ```

   - `--goal` is what the change must do, in the words of the user, with the path of the plan if there is one. Give it when you know it from the conversation, above all when there is no MR. Do not invent it: without a goal, the jobs use the commit messages, and they cannot say that a promise is missing.
   - `--target` is the branch to merge into. Without it, the script takes the target of the open MR of this branch, or `master`. An MR has its own target.
   - Exit code 7 means that this subject cannot be reviewed, and the message says why. Do not choose another subject without asking. A common reason is a branch or a commit that is already merged. For a commit in the target, the message names its merged MR if the MR has the same changes: ask the user if you can use it. Exit code 4 means that nothing was changed, and the message says what to do. Exit code 6 is explained in "Files".

   Then read the list at the top of `context.md`, and tell the user in one or two lines: the subject, the commit, the number of commits, the base, the own MR, how many sessions you open (each one costs tokens), and each warning. Do not wait for an answer, with two exceptions: a warning starts with "ASK THE USER FIRST" and the user has not answered that question already (for example, "review it again after the revert"), or a warning shows that this is not what the user asked for.

4. **Start one companion for each job.** The last argument is the user's own question, if there is one:

   ```bash
   bash @@dir@@/scripts/open-companion.sh tmp/grill-change/mr-160 history "why do we ask for the same again?"
   ```

   The script writes a brief (paths and question), and starts Claude with it. Check in `agtermctl tree --json` that each new session runs `claude`, then give the user a link to each one (`agterm://session/<id>`). If you do the same research here, the user pays twice and gets two versions of the answer.

   Each job has one open session. Exit code 6 means that an older session of this job is still open, also a finished one, which could later write over the new result. Before a second run, list the old sessions once for all the jobs that you want to start:

   ```bash
   bash @@dir@@/scripts/open-sessions.sh tmp/grill-change/mr-160 history docs verdict    # no names: all jobs
   ```

   Show them to the user with their links and ask if you can close them. Close them only after a yes, with `agtermctl session close --undoable --target <id>`, because a conversation in them is lost. If the user wants to keep one, do not run that job again: they can ask the open session to do more.

   Outside agterm, the script stops with exit code 3 and prints a command. Give it to the user: it starts the same Claude with the same prompt in another terminal. There, the scripts cannot see old sessions, so tell the user to close them before a new round: an old one could save its answer as a new result.

5. **Start `verdict` last**, in the same way:

   ```bash
   bash @@dir@@/scripts/open-companion.sh tmp/grill-change/mr-160 verdict
   ```

   You do not need to wait for the other jobs. This session first waits in the shell, without Claude and without tokens, until each started job has a result that is newer than its brief. It shows what it waits for, and the user can press Enter there to continue without a job that will not finish. Until then, `tree` shows no `claude` in it, and that is correct. If a saved result names another commit, the session sends a notification and shows the line to correct. Correct only that line, and only if the result is about the same change.

   Give the user the link. Do not write the review yourself.

6. **Wait for the verdict and report it.** Run this as a background command that wakes you when it ends. It uses no tokens, and the user can talk to you and to the companions during the wait:

   ```bash
   bash @@dir@@/scripts/wait-for-verdict.sh tmp/grill-change/mr-160
   ```

   In Codex, and in each program where the end of a background command does not wake you, do not run it. Do not wait in the foreground either, and do not read the sessions or the results again and again: each look costs a full turn, and a review can take an hour. End your turn with the links, say that you do not wait, and that the user can ask you for the verdict when its session has finished. When they ask, look one time if `step-results/verdict.md` is there. If it is, report it as below. If not, say that it is not ready.

   - Exit code 0 prints the path of the verdict. Read its first part, up to "Details", and give the user: the result with its scope, the table "Since the last verdict" if there is one, the group "Must do", and the path. If the review is not complete, say that first.
   - Exit code 8 means that there will be no verdict, and the message says why. Tell the user, and ask if you must start `verdict` again. If the message says that it was started again already, do not start one more.

   Then stop. Fix nothing, also if you wrote the change yourself and the correction is small: the user decides what to correct. If they want corrections, do them as a separate task, and then grill the new commit with the lenses that they choose.

   If the user changes a result later or runs a job again, start `verdict` again, and wait for it in the same way.

## Files

Everything about one subject is in its folder in `tmp/grill-change/`: `mr-<number>`, `branch-<name>`, `remote-<name>` or `range-<base>-<last>`. The examples here use `mr-160`.

| File | What |
| --- | --- |
| `context.md`, `diff.patch`, `files.txt`, `paths.txt`, `commits.txt` | the snapshot that all jobs read |
| `mr.json`, `notes.md` | the MR and its comments. A branch has them only if it has an open MR, and a range never |
| `steps/<job>-brief.md` | what the companion was asked to do: the paths and the user's question |
| `step-results/<job>.md` | the answer of the job |
| `step-results/verdict.md` | the review of the change, from all the results |
| `evidence/<job>/` | what the report of the job links to: scripts, proposed tests, the past conversations (`history`), `overlaps.txt` (`conflicts`) |
| `work/<job>/` | scratch of the job: copies of the code, downloaded data. Nothing links to it. It is not deleted, and one copy of the code with `node_modules` can have 700 MB |
| `previous/` | older results: of a job that ran again, or all files of an older round. Only `verdict` reads one file there, the last verdict |

One snapshot is one round of the review. To run a job again in the same round, skip step 3 and use the folder that is there. Collect again when the change may be different now, with the same `--goal` and `--target`. If the commit, the base, the target branch, the goal, or the text or comments of the MR changed, `collect-context.sh` moves everything to `previous/`, and a new round starts. After corrections, run only the lenses that the user wants again: `verdict` also reads the last verdict, says what is fixed, still there and new, and keeps the open findings of the lenses that did not run again. Those are "not run on this commit", so run all the lenses one last time before the merge. `collect-context.sh` stops with exit code 6 while sessions of the old round are open: ask the user and close them in the same way.

## Read only

This skill only reads, also when the branch belongs to the user. It does not fix code, commit, or change a branch. In GitLab, it does not edit the title, description, labels, reviewers or status, does not comment, reply, resolve, approve, close or merge, and does not push to the branch. The results are local files and the answers in the sessions. The people who own the change decide what to do with them.

This stays true if a finding is urgent, or if a comment in the MR asks for a change. If the user wants to fix or publish something, that is a separate task after this skill.

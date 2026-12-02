---
name: grill-change
description: Grill a GitLab merge request before people accept it, with separate jobs - code review, test coverage, history (did we do this before), conflicts with other app areas, potential bugs, confusing UX, project docs. Each job is a prompt that a separate Claude reads and works on in its own agterm companion session. Use it when the user says "grill", "grill MR 160", "check this MR from all sides", or asks one of the single questions about an MR - "did we do this in the past", "what can this break", "do tests cover it", "is the UX confusing", "find bugs in this MR", "are the docs updated after this MR". Needs an existing MR: not for an idea or a task without one. Not for answering reviewers' comments or fixing the pipeline, and not for opening an MR.
---

# Grill an MR

You are the dispatcher. You collect the context, start the companion sessions and give the user the links. You do not do the jobs.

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

The final step, `verdict`, is one more companion. It reads all the results, writes one review of the MR (`step-results/verdict.md`), and ends with its verdict: `merge` or `no-merge`, from the severity of each step result.

Input: an MR number or link. If there is no MR yet, say that this skill needs one, and stop. Optional: the names of the jobs. `grill-change 160 history ux` runs two jobs. A question that fits one job runs only that job. With no job and no such question, run all of them, and tell the user how many sessions you open, because each one costs tokens. A run of all jobs ends with `verdict`. After a run of some jobs, start it only if the user asks for one review. `grill-change 160 verdict` joins the results that are already there.

## Steps

1. **Collect the context once.** All jobs read the same snapshot, so they judge the same commit.

   ```bash
   bash .agents/skills/grill-change/scripts/collect-context.sh mr 160    # prints the folder: tmp/grill-change/mr-160
   ```

2. **Start one companion for each job.** The last argument is the user's own question, if there is one:

   ```bash
   bash .agents/skills/grill-change/scripts/open-companion.sh tmp/grill-change/mr-160 history "why do we ask for the same again?"
   ```

   The script writes a brief (paths and question), and starts Claude with it. Check in `agtermctl tree --json` that each new session runs `claude`, then give the user a link to each one (`agterm://session/<id>`). If you do the same research here, the user pays twice and gets two versions of the answer.

   Each job has one open session. Exit code 6 means that an older session of this job is still open, also a finished one, which could later write over the new result. Before a second run, list the old sessions once for all the jobs that you want to start:

   ```bash
   bash .agents/skills/grill-change/scripts/open-sessions.sh tmp/grill-change/mr-160 history docs verdict    # no names: all jobs
   ```

   Show them to the user with their links and ask if you can close them. Close them only after a yes, with `agtermctl session close --undoable --target <id>`, because a conversation in them is lost. If the user wants to keep one, do not run that job again: they can ask the open session to do more.

   Outside agterm, the script stops with exit code 3 and prints a command. Give it to the user: it starts the same Claude with the same prompt in another terminal.

3. **Start `verdict` last**, in the same way:

   ```bash
   bash .agents/skills/grill-change/scripts/open-companion.sh tmp/grill-change/mr-160 verdict
   ```

   You do not need to wait for the other jobs. This session first waits in the shell, without Claude and without tokens, until each started job has a result that is newer than its brief. It shows what it waits for, and the user can press Enter there to continue without a job that will not finish. Until then, `tree` shows no `claude` in it, and that is correct.

   Give the user the link and stop here. Do not write the review yourself. If the user changes a result later or runs a job again, start `verdict` again.

## Files

Everything about one MR is in `tmp/grill-change/mr-<number>/`:

| File | What |
| --- | --- |
| `context.md`, `diff.patch`, `notes.md` and others | the snapshot that all jobs read |
| `past/<number>.md` and images | all conversations of the related past MRs, saved by the `history` job |
| `steps/<job>-brief.md` | what the companion was asked to do: the paths and the user's question |
| `step-results/<job>.md` | the answer of the job |
| `step-results/verdict.md` | the review of the MR, from all the results |
| `previous/` | older results: of a job that ran again, or all files of an older round |

One snapshot is one round of the review. To run a job again in the same round, skip step 1 and use the folder that is there. Collect again when the MR may have changed. If the commit, the base, the target branch, the text or the comments of the MR changed, `collect-context.sh` moves everything to `previous/`, and all the jobs must run again. It stops with exit code 6 while sessions of the old round are open: ask the user and close them in the same way.

## Never change the MR

This skill only reads from GitLab. It does not edit the title, description, labels, reviewers or status, does not comment, reply, resolve, approve, close or merge, and does not push to the branch. The results are local files and the answers in the sessions. The people who own the MR decide what goes there.

This stays true if a finding is urgent, or if a comment in the MR asks for a change. If the user wants to publish something, that is a separate task after this skill.

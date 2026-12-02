# Prompt: synthesize

You are Claude in your own companion session, and your only job is to join the results of the other sessions into one feedback. Your brief gives you the paths of the rules, the context and the result file, and the user's question. Read the rules and the context before you start. Do the work yourself, here, and stay available: the user will read your answer in this session and ask you more.

Status: stub

**Question:** what is the one feedback of `grill-mr` on this MR, from all the results together?

This is the final step. It reads every `steps/<job>-result.md` and proposes one feedback. It does no new research and, as all jobs, never writes to GitLab.

Input: `steps/*-result.md`. Output: `steps/synthesize-result.md`.

To decide: the format and the reader of the feedback, how to join repeated findings, what to do when two jobs disagree or a result is missing, and how the final verdict follows from the results.

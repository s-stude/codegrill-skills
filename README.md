# grill

A plugin for Claude Code and a set of skills for Codex. It examines a change before the merge, with several lenses, and gives one verdict: `merge` or `no-merge`.

The change can be a GitLab merge request, a remote or local branch, or some commits. Each lens is a separate Claude session, so each question gets a fresh context. The sessions only read: they do not change the code, git or GitLab.

| Lens | The question |
| --- | --- |
| `code-review` | Is the diff well made? |
| `bugs` | How can the changed code itself fail? |
| `test-coverage` | Does each feature have a test at each feasible level, and is a use case missing? |
| `history` | What does the past of the project tell us about this change? |
| `conflicts` | What does it break in areas that it does not touch, and in other open MRs? |
| `ux` | What is unclear or too much work for the user, and how can it be simpler? |
| `docs` | Which docs must be added, corrected or removed? |

At the end, `verdict` reads the results of the lenses and writes one review with the verdict.

## Requirements

- [agterm](https://github.com/umputun/agterm) with its `agtermctl` command: each lens runs in an agterm companion session. Outside agterm, the scripts print a command to start each session in another terminal. See [Install agterm](#install-agterm).
- The `claude` CLI: the lens sessions are Claude Code, also when you start the grill from Codex.
- `bash`, `jq`, `shasum`, and git 2.38 or newer.
- `glab`, logged in to your GitLab (`glab auth status`).

## Settings

| Variable | Default | What it is |
| --- | --- | --- |
| `GITLAB_HOST` | `gitlab.com` | The host of your GitLab. If you do not set it, each script writes a warning that it uses `gitlab.com`. |
| `GITLAB_PROJECT` | none, it is necessary | The URL-encoded path of the project, for example `group%2Fproject`. Without it, the scripts stop. |

The branch to merge into is the target of the MR. For a branch or commits without an MR, it is `master`. To use another branch, name it in your request: the skill gives it to the scripts with `--target`.

## Install

### Install agterm

Install [agterm](https://github.com/umputun/agterm) before grill. agterm is a terminal for macOS. Its `agtermctl` command lets grill open a session for each lens, and you can talk to each lens session there. It runs on Apple Silicon Macs with macOS 14 or later.

With Homebrew:

```bash
brew install --cask umputun/apps/agterm
```

The cask also puts `agtermctl` on your `PATH`.

Or download the latest `.dmg` from [the releases](https://github.com/umputun/agterm/releases), open it, and move `agterm.app` to `/Applications`. Then start agterm and select **Help ▸ Install Command Line Tool…** to put `agtermctl` on your `PATH`.

Then start your Claude Code or Codex session in agterm, and make sure that `agtermctl tree` shows your session there. grill uses `agtermctl` directly, so the agterm skill is not necessary for it.

### Claude Code

```bash
claude plugin marketplace add <URL of this repo, or its local folder>
claude plugin install grill@ahalilov-codegrill
```

Then use `/grill:change 160` for all lenses, or one lens: `/grill:bugs`, `/grill:code-review`, `/grill:test-coverage`, `/grill:history`, `/grill:conflicts`, `/grill:ux`, `/grill:docs`.

To get a new version, update the marketplace and the plugin with `claude plugin`.

### Codex

Codex has no plugins in this form, so a script copies the skills to its skills folder and fills in the paths:

```bash
./install-codex.sh                 # ~/.agents/skills, the skills folder of the user
./install-codex.sh <other folder>  # for example <project>/.agents/skills
```

It makes `grill/` with the shared files, and one skill `grill-<lens>/` for each lens. In a git clone, it copies only the files in git. It replaces only the folders that it made. Run it again after each update.

Then use `$grill-change 160`, `$grill-bugs`, and so on. Codex runs commands in a sandbox: the scripts need the network, your GitLab login and the agterm socket, so give them the permission to run outside it.

## Usage

```text
/grill:change 160                   # MR 160
/grill:change my-branch             # a local or remote branch
/grill:change the last 3 commits
/grill:change 160 history ux        # only some lenses
```

## Where the results are

In the repo that you examine, in `tmp/grill-change/<subject>/run-NNN/`. Each run is one snapshot of the change, with the context, the result of each lens, the evidence, and the verdict. The folder has its own `.gitignore`, so git does not see it.

## Layout

| Path | What it is |
| --- | --- |
| `.claude-plugin/` | the plugin and marketplace manifests for Claude Code |
| `skills/<lens>/SKILL.md` | one skill for each lens, and `change` for all of them |
| `dispatch.md` | what the main session does: collect the context, start the lens sessions, wait for the verdict |
| `prompts/<lens>.md` | the prompt of each lens session, and of `verdict` |
| `rules.md`, `test-report-form.md` | rules and forms for all lens sessions |
| `scripts/` | collect the context from git and GitLab, open the sessions, and wait for the results |
| `install-codex.sh` | the install for Codex |

In `dispatch.md` and the prompts, `@@dir@@` is the folder of the plugin, and `@@skill:NAME@@` is the command of a skill. Claude Code gets their values from each `SKILL.md`. `install-codex.sh` writes the values into the files. `scripts/open-companion.sh` gives each lens session a copy of its prompt with the values filled in.

## License

MIT. See `LICENSE`.

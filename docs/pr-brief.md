# PR brief

`/vibestack:pr-brief` (Claude Code) · `$vibestack:pr-brief` (Codex)

Before you review a teammate's PR or MR, get a summary of what changes and why. The brief points you to the code worth reading first, explains what could break, and calls out new tech debt. You get the brief in chat and as an HTML page with diagrams. The agent leaves the line-by-line review to you and never posts to GitHub or GitLab.

## Requirements

- `gh` for GitHub or `glab` for GitLab, logged in to the PR's host.
- One of Node 22.18 to 22.x, Node 23.6 or later, Bun 1.1.5 or later.
- A clone of the repo. The PR's repo has to be one of the clone's remotes, so a fork with an `upstream` remote works.

## Run it

Start in the clone. Invoke `pr-brief` using your agent's skill syntax. For example, to brief PR 482, use `/vibestack:pr-brief 482` in Claude Code or `$vibestack:pr-brief 482` in Codex.

With no argument, the skill briefs the current branch's PR. A number selects a PR on `upstream` when available, otherwise `origin`. You can also pass a PR or MR URL.

| Flag | Effect |
|---|---|
| `--fresh` | Run a full brief even when nothing moved since the last one. |
| `--area <area>` | Go deeper on one area of the saved brief. |
| `--model <model>`, `--effort <effort>` | Model and effort for this run's subagents. |
| `--publish` | Also publish the page as a private claude.ai artifact when available. |
| `--unlock` | Take the PR's lock from another session. It warns you and asks first. |

On the first run in Claude Code, the skill asks whether to add its data folder to `permissions.additionalDirectories` in `~/.claude/settings.json`. With that entry, its subagents can read the brief worktree without a prompt for every file. If you say no, it won't ask again. Other agents skip this step.

## The report

1. TL;DR, with a size and risk tag such as `Size L (620 lines, 4 areas) · Risk high: drops a column the mobile app still reads`, and a table of lines changed per area.
2. Why, taken from the description, the linked ticket on any tracker it can read, and the repo's docs. The sources it used sit in a collapsed list.
3. What changes, and Impact, each with a diagram.
4. Where it could break, inside the diff or far from it. A table lists every risk with its severity and confidence. Then each risk gets a short section, with a flow diagram for each high risk.
5. Tech debt added, counting only what this PR adds.
6. Where to look: the hunks to read first, the open review threads, and questions for the author.
7. Not analyzed: areas it found but didn't explore in depth.

Each section is a list of short bullets, one point each and at most 35 words. When a point needs more, the rest sits under it in a collapsed section on the page, and the chat copy shows only the bullet. Only the TL;DR (3 bullets) and the places to look first (5) are capped. Every other list holds as many bullets as the brief finds.

Size counts added plus deleted lines and skips lockfiles, generated code, minified files, source maps and snapshots. S is under 100 lines in one area, M under 400 lines in up to three areas, L under 1,000 lines, and XL anything bigger. Risk is high when the PR touches schema or migrations, auth, money, public API or event contracts, shared infra or config, or concurrency. It's medium when the PR crosses module boundaries or changes shared utilities, and low otherwise.

The page opens in your browser. It loads its Markdown and diagram libraries from jsDelivr, so it needs a network connection.

## Running it again

When the head and base haven't moved, it reuses the saved brief with fresh review threads and starts no subagents. Pass `--fresh` to force a new one.

When the head moved, it runs a full brief and adds a "Since last brief" block. The block gives the number of new commits, or says the branch was force-pushed. It also lists the risks that went away or appeared, and counts the threads resolved and opened since.

To go deeper on one area, say "go deeper on `<area>`" after a brief, or pass `--area <area>`. It needs a saved brief at the current head. If the head moved, brief again first.

At the end, it offers to go deeper on the areas it skipped. It can also run [`blast-radius`](blast-radius.md) to check a risk you pick, or [`teach`](teach.md) to explain an area.

## What it won't do

- Write to GitHub or GitLab. Its scripts send GET requests only, plus one read-only GraphQL query on GitHub. It never comments, replies, approves, labels or merges.
- Run project code. No tests, builds or installs run unless you pick the blast-radius follow-up.
- Touch your checkout. It reads from its own worktree with git hooks off, so your branch, index and working tree stay as they are.
- Delete a published artifact. You remove those yourself.

In Claude Code with auto-memory enabled, the skill saves up to two facts per run to the repo's memory. A fact has to hold on the target branch, and the memory entry cites the commit. Suggestions from the brief and behavior that exists only in the PR never get saved. When a brief shows an existing memory entry is wrong, it fixes the entry.

## Models

Two subagents analyze intent and impact on your chat model by default. Use [`setup-vibestack`](setup-vibestack.md) to choose a different model for `pr-brief lanes`. The `--model` and `--effort` flags override that choice for one run. If your agent can't delegate, it runs the two analyses in sequence and says so. An unsupported flag stops the brief before it takes the lock.

## Storage and cleanup

Each PR/MR gets one folder, `pr-brief/<host>/<repo>/<number>/`, under the plugin's data directory. Claude Code uses `${CLAUDE_PLUGIN_DATA}`, usually `~/.claude/plugins/data/vibestack-vibestack/`. Other agents use `$XDG_DATA_HOME/vibestack` or `~/.local/share/vibestack` by default. The latest report is in `current/report.html` and `current/chat.md`.

Every run starts with a cleanup. It removes folders untouched for 7 days, and folders for this repo's PRs that are no longer open. It skips folders that an open session has locked. Don't edit these folders by hand.

## Parallel sessions

You can brief different PRs at the same time. Each PR has its own lock. A second run on the same PR stops and reports when the first run started and its last step.

When Claude Code's process is visible, you can restart an interrupted brief in the same session. [`/clear` changes the session ID](https://code.claude.com/docs/en/env-vars#:~:text=CLAUDE_CODE_SESSION_ID), so the new session can still see “locked by another run” while the original process is alive. Once that process exits, the next run can reclaim its lock.

The run ID keeps the lock across shell calls. When the host has no stable process ID or a sandbox hides the owner, the lock expires after 7 days without a recorded step. This also applies if the sandbox starts hiding the process partway through a run.

Finish a `teach` or `blast-radius` follow-up before starting another run on the same PR, even in the same session. If this session still holds the lock after an interruption or upgrade, the skill shows how to release it. Confirm the previous run has stopped before releasing its lock or using `--unlock`. A forced takeover during a write can let the previous run overwrite the new lock or report.

## When it stops

| Message | What to do |
|---|---|
| A `gh auth login` or `glab auth login` command | Log in, then run it again. |
| No remote of this clone points at the repo | Run it from a clone of that repo, or add the remote. |
| The current branch has no open PR/MR | Pass a number or URL. |
| Locked by another run | See [Parallel sessions](#parallel-sessions). |
| The head moved since the saved brief | Run a brief before going deeper. |

[All skills](README.md) · [Skill instructions](../skills/pr-brief/SKILL.md)

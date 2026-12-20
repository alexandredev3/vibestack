---
name: pr-brief
description: "Brief the user on someone else's PR (GitHub) or MR (GitLab) before they review it: what lands, why, what it touches, where it could break near or far from the diff, and the tech debt it adds, with diagrams. Read-only toward the platform and the code. Use for 'brief me on this MR' or 'brief me on PR 123', or before reviewing a teammate's change. Not a line-by-line review."
disable-model-invocation: true
allowed-tools:
  - Bash("${CLAUDE_SKILL_DIR}/scripts/prepare.sh" *)
  - Bash("${CLAUDE_SKILL_DIR}/scripts/lock.sh" *)
  - Bash("${CLAUDE_SKILL_DIR}/scripts/save.sh" *)
  - Bash("${CLAUDE_SKILL_DIR}/scripts/node-ts" *)
---

# PR brief

Brief the user on a teammate's PR or MR before they review it. The briefing says what lands, why, what it touches, where it could break inside the diff or far from it, and what tech debt it adds. It doesn't review the code line by line.

Resolve paths from this file. For each Vibestack skill named in bold, read and follow `../<name>/SKILL.md`.

In the commands below, `S` stands for the absolute path of this skill's `scripts` folder. In Claude Code, `D` is `${CLAUDE_PLUGIN_DATA}`. Pass that expanded path to `prepare.sh` with `--data "D"`. In other agents, omit `--data` and let the script choose the data folder.

## Ground rules

- **Read-only toward the platform.** Never comment, reply, approve, label, merge or edit the PR/MR, its threads or its issues. The scripts use GET requests and one read-only GitHub GraphQL query.
- **Read-only toward code.** Run no tests, builds, installs or project scripts. Code runs only in a blast-radius follow-up the user picks.
- **Never touch the user's checkout.** All reading happens in the MR folder's worktree, which `prepare.sh` manages. Don't edit files in it.
- **One MR per run.** The user starts every run. A second MR is a second run.
- **Humanize.** Every sentence the user reads goes through the **humanizer** skill in embedded mode.

## Invocation

```
pr-brief [<number>|<url>] [--fresh] [--area <area>] [--model <model>] [--effort <effort>] [--publish] [--unlock]
```

| Argument | Meaning |
|---|---|
| none | the PR/MR of the current branch |
| `<number>` | a PR/MR of the `upstream` remote when there is one, else `origin` |
| `<url>` | any PR/MR URL whose repo is one of this clone's remotes |
| `--fresh` | run a full brief even when nothing moved |
| `--area <area>` | go deeper on one area of the saved brief |
| `--model`, `--effort` | the model and effort of this call's subagents |
| `--publish` | also publish the page as a private claude.ai artifact |
| `--unlock` | take the MR's lock from another session, after a warning and the user's yes |

**Delegation.** Follow [the delegation guide](../playbook/references/delegation.md) for the `pr-brief lanes` role. Inherit the chat model by default. Apply `--model` and `--effort` only to this call. If the host can't honor an explicit flag, stop before preparing the brief and list supported choices when known.

If the host can't delegate, follow each lane file yourself in sequence, including its output and validation steps. Say which lanes you ran yourself. This also applies to "go deeper".

## 1. First run: read access

**Claude Code only.** The worktree under `D/pr-brief/` is outside the repo, so Claude Code may ask before each read. Check `~/.claude/settings.json`. If `permissions.additionalDirectories` lacks `D/pr-brief` (with `D` written out) and `D/pr-brief/.no-settings` doesn't exist, ask the user once whether to add it. Say it lets every session read the brief worktrees without prompts. On yes, add the entry and keep the rest of the file as it is. On no, create the `.no-settings` file and carry on.

## 2. Prepare

For a "go deeper" follow-up, use the same PR/MR and pass the requested area with `--area`. From the clone's root, run:

```
"S/prepare.sh" [--data "D"] [--fresh] [--area <area>] [<number>|<url>]
```

It resolves the PR/MR, takes the MR folder's lock, runs the cleanup pass, fetches the head with hooks off, moves the worktree, and writes the inputs. Keep the `run_id` printed on success. Put `--run <run_id>` first on every step, save and release for this run, even in a new shell. The other key=value lines are also saved to `<inputs>/meta.env`. `prepare.sh -h` documents every key.

| Exit | Do |
|---|---|
| 0 | Go on. This session now holds the lock. |
| 1 | If Claude Code needs the plugin data path, retry with the expanded `--data "D"`. Otherwise show the error and stop. |
| 2 | Show the `login=` command and stop. |
| 3 | Show the error and stop. |
| 4 | Show the owner. If there's a `hint=` for this session, follow the recovery steps below. Otherwise explain that the user can pass `--unlock` if the run has stopped. Then handle `--unlock` as described below, or stop. |
| 5 | Show the error and stop. It means there's no saved brief, or the head moved since it, so "go deeper" needs a fresh brief first. |

**This session's lock.** If `prepare.sh` or `lock.sh take` prints a `hint=`, a follow-up or an older version of the skill may still be using the worktree. Only after confirming that run has stopped, release its lock with the original run ID. If the ID is unavailable, use `"S/lock.sh" release <folder>` in the same session. Retry the blocked command. If you can't confirm the run stopped, leave the lock in place and stop.

**`--unlock`.** Never pass `--unlock` to `prepare.sh` on the first try. Only after exit 4, and only when the user gave `--unlock`, warn them that the other run may still be working and simultaneous runs can mix commits. Ask the user whether to take the lock. On yes, retry with `--unlock` and use the new run ID. If you can't ask, stop.

If `removed=` lists folders, say in one line that the cleanup removed them.

If you stop before saving, run `"S/lock.sh" --run <run_id> release <folder>`. A successful save releases the lock. If a step or save reports lost ownership, stop immediately. Never use another run's ID.

## 3. Reuse

With `mode=reuse`, the head and base are the ones already briefed. Spawn no subagents. Re-render the saved lanes with the fresh threads:

```
"S/node-ts" "S/render.ts" report --inputs <inputs> --lanes <previous> --stage <stage> --folder <folder>
"S/save.sh" --run <run_id> <folder> <stage>
```

Then show the result (step 6) with one line on top: reused from the brief of `<briefed_at>`, and `--fresh` forces a new one.

## 4. Full run

With `mode=full`:

1. **Memory.** In Claude Code with auto-memory enabled, read entries in this repo's `MEMORY.md` about the touched paths or their subsystems. Otherwise skip this step.
2. **Lanes.** Run `"S/lock.sh" --run <run_id> step <folder> lanes`. Delegate the two lanes in parallel when possible. Give each the absolute path of its lane file, `<inputs>/meta.env`, the worktree, any memory entries, and its output path.
   - Follow `references/intent-lane.md` to write `<inputs>/lanes/intent.json`.
   - Follow `references/impact-lane.md` to write `<inputs>/lanes/impact.json`.
3. **Check the lanes.** Run `"S/node-ts" "S/render.ts" check intent|impact <file>` on each output. Retry a missing or invalid file once with the same brief and a fresh subagent when available. If the retry fails, release the lock and stop, naming the lane. Then run `git -C <worktree> status --porcelain`. Output there means a lane wrote files. Restore the worktree with `git -C <worktree> checkout -- . && git -C <worktree> clean -fd`, and say so in the reply.
4. **Your part.** Read `<inputs>/diff.patch`, both lane files, and with `delta_from` set, `<previous>/impact.json` and `<inputs>/range-diff.txt`. Write `<inputs>/lanes/parent.json` as this skill's `references/report-format.md` describes: the TL;DR, the risk level, the tech debt, where to look, questions for the author, and the delta. Check it with `render.ts check parent`.
5. **Humanize.** Run the **humanizer** skill in embedded mode over every prose field of the three files. Keep code, paths, links and identifiers exactly as they are, keep every list a list of short bullets, and leave each bullet's `more` under its point. Check all three files again.
6. **Render and save.**
   ```
   "S/lock.sh" --run <run_id> step <folder> saving
   "S/node-ts" "S/render.ts" report --inputs <inputs> --lanes <inputs>/lanes --stage <stage> --folder <folder> [--previous <previous>]
   "S/save.sh" --run <run_id> <folder> <stage>
   ```
   Pass `--previous` when `previous=` isn't empty, so the delta block can count resolved and new threads.

## 5. Go deeper

With `mode=deeper`, keep the lock and run ID from step 2.

1. Match the requested area to an `id` or `label` in `<folder>/current/impact.json` under `areas`. If nothing matches, release the lock, list the areas and stop.
2. Run the impact lane as in step 4, in "go deeper" mode on that area. Write `<inputs>/lanes/area.json` and check it with `render.ts check area`.
3. Merge and re-render:
   ```
   "S/node-ts" "S/render.ts" merge-area --impact <folder>/current/impact.json --area <inputs>/lanes/area.json --out <inputs>/lanes/impact.json
   ```
   Copy `intent.json` and `parent.json` from `<folder>/current/` into `<inputs>/lanes/`. If the new area changes the TL;DR, the risk level or where to look, update `parent.json` and run the humanizer on what you changed. Then render with `--previous <folder>/current` and save, as in step 4.6.

## 6. Show the result

- Print `<folder>/current/chat.md` as it is. It has every section, with one line in place of each diagram and one for the sources.
- Open `<folder>/current/report.html` in the browser: `open` on macOS, `xdg-open` on Linux. Elsewhere, print the path.
- With `--publish`, use the Artifact tool only if it can publish a private claude.ai artifact. Otherwise, say the page is available locally and skip publishing. Publish `<folder>/current/report.html`. If `<folder>/artifact-url` exists, pass that URL to update the same artifact. Write the returned URL to `<folder>/artifact-url`. Never delete an artifact.

## 7. Memory

**Claude Code only.** When auto-memory is enabled for this repo, save at most two facts per run. A fact qualifies only when all of these hold:

- It's true on the target branch tip. Check it with `git show <target_ref>:<path>` at `<target_sha>`, and cite the path and the short SHA.
- The code doesn't already state it plainly. A module list or a file layout doesn't qualify.
- It isn't behavior that exists only in this PR/MR, and it isn't one of the brief's own risks, suggestions or questions.

When the brief shows that an existing memory entry is wrong on the target branch, fix it or delete it. Follow the memory format from your system prompt. Say in one line what you saved or fixed.

## 8. Offer follow-ups

Run one follow-up at a time per PR/MR. If `take` reports a held lock, show the owner. Follow step 2 for a `hint=` about this session's lock. Otherwise stop.

End with a short list:

- "Go deeper" on each area under "Not analyzed", by name.
- **blast-radius** on a risk the user picks. This runs code. Before it starts, run `"S/lock.sh" take <folder> --step blast-radius`. Only on success, run it in the worktree. When it ends, run `"S/lock.sh" --run <run_id> release <folder>` with the new ID from `take`.
- **teach** on an area, under the same lock with `--step teach`.

## Storage

Each PR/MR has one folder, `pr-brief/<host>/<repo>/<number>/`, under the data folder. Outside Claude Code this defaults to `$XDG_DATA_HOME/vibestack` or `~/.local/share/vibestack`. Use the absolute `folder` printed by `prepare.sh`.

- `lock`: the lock. It's a symlink that names the owner.
- `worktree/`: the PR/MR head, checked out with hooks off.
- `inputs/`: what `prepare.sh` read in the latest run, plus the lane files.
- `current`: the latest saved brief, swapped in with one rename.
- `mr.env`, `last-used`: what cleanup reads.
- `artifact-url`: the published page, when there is one.

At the start of every run, cleanup removes unlocked folders untouched for 7 days, in any repo. It also removes unlocked folders of this clone's repos whose PR/MR is no longer open. A visible live process keeps its lock regardless of age. If there's no stable process ID or a sandbox hides the owner, the lock expires after 7 days without a recorded step. Never edit these folders by hand. The scripts' `-h` output documents each one, and `references/model/` holds the TLA+ model of the lock and the save, with the rules it checks.

## Reply

Give the chat report, the path of `report.html`, the artifact link when `--publish` ran, one line on memory if used, and the follow-ups. Say what didn't run: an unread ticket, threads that weren't available, or a lane that was retried.

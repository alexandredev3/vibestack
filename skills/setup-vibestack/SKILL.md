---
name: setup-vibestack
description: Configure which models vibestack uses per role and at what reasoning budget. Detects the models your agent can run and writes a models file for that agent, which overrides the skill defaults. Use for "configure vibestack models", "vibestack budget", or changing vibestack's model choices.
---

# Setup vibestack

Write `~/.config/vibestack/models/<agent>.md`, the file that sets vibestack's model per role. `<agent>` is the agent you run in: `claude-code`, `codex`, `cursor`, or `antigravity`, or another agent's name in lowercase with dashes. If you can't tell which agent you run in, ask the user. Each agent gets its own file because each runs different models and spells them its own way, so a run here never changes another agent's file. Vibestack skills read the file when they pick a model.

Other vibestack skills named here in bold live at `../<name>/SKILL.md` from this file. A principle skill's folder adds the `principle-` prefix. Read and follow that file when a step names one, since most vibestack skills load only when the user calls them.

## Steps

### 1. Detect available models

Enumerate the models and reasoning levels available to subagents in this session. Use the host's subagent model list when available, or the values its subagent tool schema lists. In Claude Code, use the Agent tool's `model` and `effort` choices. If neither source lists choices, ask the user which models and reasoning levels they can use. Write each confirmed pair as `<model> <effort>` using the host's exact spelling. Apply the same check to every role, including `pr-brief lanes`. The aliases `inherit-parent` and `auto` are always valid.

### 2. Load current state

The default role-to-model mapping is the file shape shown in step 5 below. If this agent's models file already exists, read it and treat its `# budget` line and its role values as the current choices. In Claude Code with no models file, read `~/.claude/rules/vibestack-models.md` if it exists. Older setups wrote the choices there, as a rule Claude Code loads into every session, so treat it as the current file and delete it in step 5. Otherwise start from those defaults. A line whose role is not in step 5, such as `hardest tasks`, `architect runners`, `reflect tooling`, or `why investigators`, is from a retired role. Drop it.

An older file can spell a model the way another agent does, such as a Cursor slug. When a value names a detected model under another spelling, rewrite it the way step 1 writes models. In Claude Code, a `claude-<family>-<ver>-<effort>` slug, with or without a trailing `-fast`, becomes `<family> <effort>`, so `claude-opus-5-5-high-fast` becomes `opus high`. Keep every other value, whatever its provider, including `gemini-*` and `grok-*` entries. If step 1 didn't detect one, step 3 marks its role as needing a choice. Tell the user which entries you rewrote.

A file without the `# defaults: 3` line comes from an older setup. That setup wrote a line for every role, so some of its values are old defaults, not choices. Before step 3, replace these values:

- An `arena cross-judge pool` list of exactly one `fable` entry, one `opus` entry, and one `sonnet` entry, in any order, takes the role's step 5 list.
- A `# budget: unlimited` line becomes `large`, because no role runs above `xhigh`.

Every other value is the user's choice and stays, including every `inherit-parent` or `auto` value. Tell the user which values you replaced.

### 3. Budget, map, and confirm

**(a) Ask for a budget.** Prefer AskUserQuestion over free text. Offer these three options with these exact labels, and name the current budget when the file records one. With no file, say that `large` matches the skill defaults.

- `large — xhigh reasoning`
- `medium — high reasoning`
- `small — medium reasoning`

**(b) Apply it.** Build the working table from the skill defaults, and on a re-run keep any role you changed by family, list, or alias (`inherit-parent`, `auto`). Families are the ones Phase A of the **arena** skill defines, so Fable is its own family. Each role has a target effort, which is its default's effort moved by the budget. `large` keeps it, `medium` lowers it one step, and `small` lowers it two steps, on the ladder `xhigh` > `high` > `medium` > `low`. No role runs above `xhigh`, and a target at the bottom of the ladder stays there. Most defaults are at `xhigh`, and each budget label names where those land. Set the effort token of every real model in the role, panel entries included, to the role's target. The effort token is the last token. If the result is not a detected model, use the same model at the highest detected effort at or below the target, else mark the role as needing a choice. `inherit-parent` and `auto` do not change. So `medium` turns `opus xhigh` into `opus high` and `opus high` into `opus medium`, and `small` turns them into `opus medium` and `opus low`.

**(c) Show the roles and confirm.** Show every role with its model, marking any real model not in the detected set as needing a choice. Also list each line step 2 dropped. Ask whether to accept as-is or change specific roles, offering the detected models at `xhigh` or below plus `inherit-parent` and `auto` (both mean: this role runs on the parent chat model) as the options. Prefer AskUserQuestion over free text. For panel roles (arena runners, interrogate reviewers) the value is a list, and one subagent runs per entry, alias entries included, so the list length sets the count. `arena cross-judge pool` is also a list, but Arena runs one judge. It tries only values from a model family other than the parent's, in list order, so order it by preference. `opus`, `sonnet`, `haiku`, and `fable` are separate families. An `inherit-parent` or `auto` value never judges. `swarm workers` is the default model for every worker unless a race or comparison assigns another model per arm. `pr-brief lanes` sets the two lanes of the **pr-brief** skill and its "go deeper" lane. Its default, `inherit-parent`, keeps them on the parent model, and a run's `--model` and `--effort` flags override it.

### 4. Validate

Every real model written must be in the detected set and at `xhigh` or below. `inherit-parent` and `auto` always pass. If a chosen real model is not available, stop and ask again.

### 5. Write the file

Write `~/.config/vibestack/models/<agent>.md`, creating the folder if needed, with no frontmatter, the comment lines with this agent's name in the first, the `# defaults: 3` line, a `# budget` line with the chosen label and the effort that label names, and one line per role, using the same labels playbook uses. Overwrite the whole file so re-runs stay idempotent, and leave other agents' files alone. If step 2 read `~/.claude/rules/vibestack-models.md`, delete it now. Never put role lines in CLAUDE.md or AGENTS.md. Shape, as Claude Code writes it:

```
# vibestack models for claude-code. One line per role. Delete a line to fall back to the skill default.
# A value is `<model> <effort>`. Pass them as the subagent call's model and reasoning level.
# `inherit-parent` or `auto` as a value: the role runs on the parent chat model (omit the model and reasoning level). Alias entries in a panel list still count toward its fan-out.
# defaults: 3
# budget: large (xhigh)
feature, refactoring: opus xhigh
bug-fix: opus xhigh
perf-issue: opus xhigh
hillclimb: opus xhigh
judgment and prose: opus xhigh
arena runners: fable high, opus high, sonnet high
arena cross-judge pool: opus high, sonnet high
swarm workers: opus high
interrogate reviewers: fable high, opus high, sonnet high
pr-brief lanes: inherit-parent
```

### 6. Confirm

Tell the user where you wrote the file and that vibestack skills read it on their next run. If step 5 deleted `~/.claude/rules/vibestack-models.md`, say the choices moved. Re-running this skill updates this agent's file only.

### 7. Offer a verification skill (optional)

For both offers, check the project's skills where this agent loads them. Use `.claude/skills/` in Claude Code and `.agents/skills/` in Codex, Cursor and Antigravity. Also check `.cursor/skills/` in Cursor. If another agent already has a verification skill, reuse its harness where possible.

Check whether the project has a way to drive the real app for proof (a `verify-*` skill, or an existing harness). If not, offer once: "want a project-local verification skill, so agents can drive the app the way a user does and prove changes work? I can generate one now." On yes, read and follow the **create-verification-skill** skill. On no, move on without pushing.

### 8. Offer a formal verification skill (optional)

Check whether the project already has a formal verification skill (a project skill that runs a model checker, a proof, or another verifier against the code). If not, offer once: "want a formal verification skill, so agents can prove a key property of your code holds in every case in scope, not only the cases tests reach? I can generate one now." On yes, read and follow the **create-formal-verification-skill** skill. On no, move on without pushing.

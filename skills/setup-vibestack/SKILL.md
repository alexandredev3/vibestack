---
name: setup-vibestack
description: Configure which models vibestack uses per role and at what reasoning budget. Detects your available models and writes an always-applied rule that overrides the skill defaults. Use for /vibestack:setup-vibestack, "configure vibestack models", "vibestack budget", or changing vibestack's model choices.
---

# Setup vibestack

Write `~/.claude/rules/vibestack-models.md`, an always-applied rule that sets vibestack's model per role. Claude Code loads every `.md` in `~/.claude/rules/` into each new session.

Other vibestack skills named here, in bold or as `/vibestack:<name>`, live at `${CLAUDE_SKILL_DIR}/../<name>/SKILL.md`. A principle skill's folder adds the `principle-` prefix. Read and follow that file when a step names one, since the Skill tool can't load them.

## Steps

### 1. Detect available models

Enumerate the models you can pass to an `Agent` call in this session. They are the `model` values the Agent tool schema lists (`opus`, `sonnet`, `haiku`, `fable`), each with an effort from its `effort` values (`low` through `max`). That is the dependable source. Write a real model as `<model> <effort>`, such as `opus xhigh`. If you cannot detect any, ask the user to paste the models they have access to. Never write a real model you have not confirmed is available. The aliases `inherit-parent` and `auto` are always valid even though they are not detected models.

### 2. Load current state

The default role-to-model mapping is the rule shape shown in step 5 below. If `~/.claude/rules/vibestack-models.md` already exists, read it and treat its `# budget` line and its role values as the current choices. Otherwise start from those defaults. A line whose role is not in step 5, such as `hardest tasks`, `architect runners`, `reflect tooling`, or `why investigators`, is from a retired role. Drop it.

A rule from an older setup can hold Cursor model slugs. Rewrite each `claude-<family>-<ver>-<effort>` slug, with or without a trailing `-fast`, as `<family> <effort>`, so `claude-opus-5-5-high-fast` becomes `opus high`. Claude Code runs Claude models only, so a `gemini-*`, `grok-*`, or other non-Claude entry is an old default. In a panel role (`arena runners`, `arena cross-judge pool`, `interrogate reviewers`) it becomes `sonnet high`. In any other role, drop it, so the role takes its step 5 default. Tell the user which entries you replaced.

A rule without the `# defaults: 3` line comes from an older setup. That setup wrote a line for every role, so some of its values are old defaults, not choices. Before step 3, replace these values:

- An `arena cross-judge pool` list of exactly one `fable` entry, one `opus` entry, and one `sonnet` entry, in any order, takes the role's step 5 list.
- A `# budget: unlimited` line becomes `large`, because no role runs above `xhigh`.

Every other value is the user's choice and stays, including every `inherit-parent` or `auto` value. Tell the user which values you replaced.

### 3. Budget, map, and confirm

**(a) Ask for a budget.** Prefer AskUserQuestion over free text. Offer these three options with these exact labels, and name the current budget when the rule records one. With no rule, say that `large` matches the skill defaults.

- `large — xhigh reasoning`
- `medium — high reasoning`
- `small — medium reasoning`

**(b) Apply it.** Build the working table from the skill defaults, and on a re-run keep any role you changed by family, list, or alias (`inherit-parent`, `auto`). Families are the ones Phase A of the **arena** skill defines, so Fable is its own family. Each role has a target effort, which is its default's effort moved by the budget. `large` keeps it, `medium` lowers it one step, and `small` lowers it two steps, on the ladder `xhigh` > `high` > `medium` > `low`. No role runs above `xhigh`, and a target at the bottom of the ladder stays there. Most defaults are at `xhigh`, and each budget label names where those land. Set the effort token of every real model in the role, panel entries included, to the role's target. The effort token is the last token. If the result is not a detected model, use the same model at the highest detected effort at or below the target, else mark the role as needing a choice. `inherit-parent` and `auto` do not change. So `medium` turns `opus xhigh` into `opus high` and `opus high` into `opus medium`, and `small` turns them into `opus medium` and `opus low`.

**(c) Show the roles and confirm.** Show every role with its model, marking any real model not in the detected set as needing a choice. Also list each line step 2 dropped. Ask whether to accept as-is or change specific roles, offering the detected models at `xhigh` or below plus `inherit-parent` and `auto` (both mean: this role runs on the parent chat model) as the options. Prefer AskUserQuestion over free text. For panel roles (arena runners, interrogate reviewers) the value is a list, and one subagent runs per entry, alias entries included, so the list length sets the count. `arena cross-judge pool` is also a list, but Arena runs one judge. It tries only values from a model family other than the parent's, in list order, so order it by preference. `opus`, `sonnet`, `haiku`, and `fable` are separate families. An `inherit-parent` or `auto` value never judges. `swarm workers` is the default model for every worker unless a race or comparison assigns another model per arm. `pr-triage lanes` sets the two lanes of `/vibestack:pr-triage` and its "go deeper" lane. Its default, `inherit-parent`, keeps them on the parent model, and a run's `--model` and `--effort` flags override it.

### 4. Validate

Every real model written must be in the detected set and at `xhigh` or below. `inherit-parent` and `auto` always pass. If a chosen real model is not available, stop and ask again.

### 5. Write the rule

Write `~/.claude/rules/vibestack-models.md` with no frontmatter, the comment lines, the `# defaults: 3` line, a `# budget` line with the chosen label and the effort that label names, and one line per role, using the same labels playbook uses. Overwrite the whole file so re-runs stay idempotent. Never put role lines in CLAUDE.md or AGENTS.md. Shape:

```
# vibestack model configuration. One line per role. Delete a line to fall back to the skill default.
# A value is `<model> <effort>`. Pass them as the Agent call's `model` and `effort`.
# `inherit-parent` or `auto` as a value: the role runs on the parent chat model (omit Agent `model` and `effort`). Alias entries in a panel list still count toward its fan-out.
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
pr-triage lanes: inherit-parent
```

### 6. Confirm

Tell the user the rule was written and that it applies to new sessions. Re-running this skill updates it.

### 7. Offer a verification skill (optional)

Check whether the project has a way to drive the real app for proof (a `verify-*` skill, or an existing harness). If not, offer once: "want a project-local verification skill, so agents can drive the app the way a user does and prove changes work? I can generate one with /vibestack:create-verification-skill." On yes, read and follow `/vibestack:create-verification-skill`. On no, move on without pushing.

### 8. Offer a formal verification skill (optional)

Check whether the project already has a formal verification skill (a project skill that runs a model checker, a proof, or another verifier against the code). If not, offer once: "want a formal verification skill, so agents can prove a key property of your code holds in every case in scope, not only the cases tests reach? I can generate one with /vibestack:create-formal-verification-skill." On yes, read and follow `/vibestack:create-formal-verification-skill`. On no, move on without pushing.

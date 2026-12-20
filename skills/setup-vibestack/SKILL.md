---
name: setup-vibestack
description: Configure optional model and reasoning preferences for Vibestack workers in the current coding agent. Use when asked to set up Vibestack, adjust its reasoning budget or change its model choices.
---

# Set up Vibestack

Workers inherit the parent model and reasoning level until the user chooses overrides. Read [delegation](../playbook/references/delegation.md) for the current host's preferences file, legacy fallback and worker selection rules.

## Choose models

1. Identify the host. If uncertain, ask before choosing a file. Inspect the subagent options available in this session. If the host has no delegation or model controls, explain what it can do and skip preferences it cannot apply.
2. Load existing choices for this host only. Keep explicit overrides, including repeated panel entries. Show any unsupported choices to the user before changing them. In Claude Code, check for `~/.claude/rules/vibestack-models.md` even if `claude-code.md` exists. Leave the old rule untouched.
3. Offer to inherit throughout or customize specific roles. List available models and their supported reasoning levels. If the host cannot enumerate them, ask the user to confirm any explicit selections. Never guess a model name.
4. If the user wants a reasoning budget, offer large, medium or small. Show the exact effort each corresponds to on their chosen models, from the highest supported level down. Leave inherited roles alone. Omit effort on hosts without that control. Preserve existing effort choices unless the user asks to change them.
5. Show the resulting choices and file path. If the old Claude rule exists, warn that Claude Code can still load it at startup and point out any conflicting roles. Confirm before writing. A panel gets one worker per entry. The cross-judge pool is an ordered list of alternatives for a single judge. Omit that line for automatic selection.

## Save choices

Write only this host's file under `~/.config/vibestack/models/`, creating the folder if needed. Use the role labels below. Each value is `inherit-parent` (also spelled `auto`) or a host model ID optionally followed by its effort. Separate panel entries with commas.

```text
feature, refactoring: inherit-parent
bug-fix: inherit-parent
perf-issue: inherit-parent
hillclimb: inherit-parent
judgment and prose: inherit-parent
arena runners: inherit-parent, inherit-parent, inherit-parent
interrogate reviewers: inherit-parent, inherit-parent, inherit-parent
swarm workers: inherit-parent
pr-brief lanes: inherit-parent
```

For a custom judge pool add `arena cross-judge pool: <first choice>, <second choice>` using actual supported values. Do not write placeholders. An inherited entry cannot provide a different family.

Re-running setup updates the same file. If all roles inherit and there are no previous settings, no file is needed. Tell the user what changed and that the next run picks it up.

## Optional project checks

Check the project's harnesses and local skills. If the project lacks a way to exercise the real app, offer [create-verification-skill](../create-verification-skill/SKILL.md). If it lacks formal checks, offer [create-formal-verification-skill](../create-formal-verification-skill/SKILL.md). Follow each skill only if the user accepts it.

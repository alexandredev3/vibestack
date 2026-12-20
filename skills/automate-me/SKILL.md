---
name: automate-me
description: "Use for \"automate me\", \"create/update/refresh my -mode skill\", \"turn/capture my preferences or working style into a skill\", or wanting agents to follow how the user works. Drafts or revises a personal -mode skill, optionally pulling fresh evidence from recent transcripts."
disable-model-invocation: true
---

# Automate me

A guided flow for turning the user's working conventions into a skill agents will follow. The output is one `-mode` skill tailored to them (e.g. `jay-mode`, `priya-mode`).

Read sibling skills at `../<name>/SKILL.md` relative to this file. For principles, prefix the folder name with `principle-`.

## Flow

### 0. Check for an existing skill

Look for `<handle>-mode/SKILL.md` under the host's project and personal skill folders, including any existing category for the user. Claude Code defaults to `.claude/skills/` and `~/.claude/skills/`, Codex to `.agents/skills/` and `~/.agents/skills/`. If one exists, confirm intent unless the user already specified it.

- Update the existing skill (default for repeat runs)
- Start fresh (rare, ask why before doing it)

Update mode changes the rest of the flow:
- Step 1 mines only history since the skill was last edited. For a tracked skill use `git log -1 --format=%cI -- <path>`, otherwise use the file's modification time.
- Step 2 asks what's changed or missing, not what to capture from zero.
- Step 4 edits the existing file in place. Preserve sections the user hasn't contradicted. Revise ones with new evidence. Add new sections only for genuinely new rules.

### 1. Mine their history

Follow [session evidence](../playbook/references/history.md) for the active workspace. If history is unavailable, say so and go to step 2.

Survey recent conversations for recurring patterns. Split the last 2–4 weeks into slices. When [delegation](../playbook/references/delegation.md) is available, give each worker only the identified sessions in its slice. Otherwise review the slices yourself. Keep a short list of patterns and evidence pointers for each slice.

- Response preferences (length, tone, format, "dumb it down" corrections)
- Delegation habits (subagents, models, specialized workflows, parallelism)
- Verification posture (what "done" means, unit tests vs live repro, reviewers)
- Code and prose discipline (style, principles cited, lint/format tools)
- Process conventions (worktrees, commits, PRs, review/merge tooling)
- Meta preferences (fixing skills mid-task, proposing new ones)

Cross-check across slices before elevating a signal. Patterns seen in 2+ slices are high-confidence. Lone signals are weak and usually get dropped.

### 2. Ask the user directly

Mining misses intent that hasn't come up yet. Use structured questions if available or ask in plain text. Ask one or two at a time with up to four options each. Allow multiple selections for categories. Start broad ("Which areas matter most?"), then follow up on selected areas with specific options. After the structured rounds, one free-form chat question catches anything the options missed.

Don't dump 20 questions.

### 3. Cluster findings

Group the combined signals into sections. Common ones (use only what applies):

- **Response style**: length, tone, format.
- **Autonomy**: how much to do without asking, MCP tool use.
- **Understand first**: which skills to reach for when scoping or investigating a change.
- **Subagents**: default, parallelism, model-to-task, specialized workflows.
- **Prose / code discipline**: principles, lint tools, style guides.
- **Review and verify**: repro posture, verification skills, live-testing tools.
- **Process**: git worktrees, commits, PRs, review/merge tooling.
- **Skills**: skill-authoring habits, fix-the-skill-first, proposing new skills.

The **playbook** skill shows the shape. Read it for granularity. Don't copy its content. The user's rules are not the same as playbook's.

### 4. Draft the skill

Use the host's `skill-creator` if installed. Otherwise draft a `SKILL.md` with YAML frontmatter and a Markdown body.

- Preserve an existing skill's location. For a new mode, write `<handle>-mode/SKILL.md` in the project skill folder from step 0, or the personal one on request. Set the frontmatter `name` to `<handle>-mode`.
- Handle: the user's first name or chosen identifier.
- Describe the user's name, `<handle>-mode` and requests to work in their style. Keep `description` as one YAML scalar. Quote it or use `description: >-` with indented continuation lines when needed.
- Default to explicit invocation unless the user requests automatic use. In Claude Code set `disable-model-invocation: true` in frontmatter. In Codex set `policy.allow_implicit_invocation` to `false` in the skill's `agents/openai.yaml`. If the host has no such control, tell the user.

### 5. Iterate on prose

Apply the **humanizer** skill and any available `skill-creator` writing guidelines to every line.

Show the draft to the user and take feedback. Expect multiple iterations. Cut ruthlessly. A mode skill is not a manual.

### 6. Land it

For a project skill, work in a worktree off the default branch, commit and open a PR. Keep personal skills local.

## Guardrails

- **Don't overfit to one conversation.** A preference stated once and contradicted another time is noise. Require multiple instances before codifying it.
- **Don't be clever.** Restating other skills' contents, inventing metaphors, or writing "poetic" prose for an agent reader is cost without benefit. Keep it operational.
- **Reference, don't inline.** Other skills the user relies on should appear as path references, not pasted excerpts. Same for any principle docs they maintain elsewhere.
- **Keep sections minimal.** Only add a section if the user has a specific, non-default rule there. "Communicate clearly" is not a section. "Short paragraphs. Tables when comparing options. Bullets only when items are genuinely parallel." is.
- **Name conventions generic.** Use "the user" or "the human" in imperatives, not the author's first name.
- **Don't force symmetry.** If a user has no process rules worth writing down, skip the Process section entirely.

## Evaluation

A `-mode` skill is subjective output. A `skill-creator`-style test/iterate benchmark loop isn't useful here. Vibe-check with the user: does it read like them? Did it miss anything? Then ship.

Run a description-optimization loop only if the skill's trigger accuracy turns out to be a problem in practice.

## When not to use

- User wants a task-specific skill (not working conventions): `skill-creator` alone, no mining required.
- User wants to capture one narrow workflow (e.g. "how I write commit messages"). That's a regular skill, not a mode skill.


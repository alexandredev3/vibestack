---
name: reflect
description: Mine the active transcript for durable learnings and route each to a concrete edit on an existing skill. Use when the user says reflect.
disable-model-invocation: true
---

# Reflect

Mine this conversation for durable learnings and route each to an edit on an existing skill.

Follow [session evidence](../playbook/references/history.md) to read this run's transcript. If it's unavailable, limit findings to the visible conversation and say so. Look for corrections the user gave, commands and quirks the agent had to discover, context the user supplied that the agent could have fetched, checks that were skipped or never run on the real artifact, and skills that should have fired.

Keep a finding only if it will still hold in six months, would change what a future agent does, and routes to a skill the session used. Read that skill first and drop what it already says clearly. Drop one-offs and details that drift, such as SHAs, versions and counts. A skill that should have fired gets its description tuned. What a lint, script or check could enforce goes to the backlog, not into prose.

Present Accepted (problem, proposal, skill), Rejected (reason) and Backlog, and wait for approval before editing any skill.

Never edit a cached plugin. Before approval, show the destination under the host's project or personal skills folder. Claude Code defaults to `.claude/skills/` or `~/.claude/skills/`, Codex to `.agents/skills/` or `~/.agents/skills/`. After approval, update the existing local skill or copy the installed skill there. Preserve invocation metadata and check that sibling references still resolve from the copy. For missing siblings, use the original plugin's skills directory. Never open a PR or push.

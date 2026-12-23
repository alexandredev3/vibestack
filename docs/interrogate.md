# Have reviewers try to break a change

`/vibestack:interrogate` (Claude Code) · `$vibestack:interrogate` (Codex)

Independent reviewers try to reproduce failures in your change or design. The agent reruns each reported failure and shows the command and output for every bug it confirms. It explains why it dropped other findings and leaves fixes to you.

> Review this branch, including my uncommitted edits. Try to make two workers claim the same job and show me how to reproduce it.

The review requires fresh workers with separate worktrees.

[All skills](README.md) · [Skill instructions](../skills/interrogate/SKILL.md)

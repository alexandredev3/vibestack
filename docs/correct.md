# Prevent recurring mistakes in a repo

`/vibestack:correct` (Claude Code) · `$vibestack:correct` (Codex)

The agent looks through commits and review feedback for mistakes that have happened at least twice. It fixes the most frequent ones, starting with changes to the code's structure or types. For each new check, it shows that the check catches a real past mistake.

> Two PRs added imports from private modules. Find what made that possible and stop the next one from slipping through.

This changes the repo and makes a separate commit for each kind of mistake. To propose edits to skill instructions, use [reflect](reflect.md).

[All skills](README.md) · [Skill instructions](../skills/correct/SKILL.md)

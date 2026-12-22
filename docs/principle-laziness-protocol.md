# Keep a refactor small

`/vibestack:principle-laziness-protocol` (Claude Code) · `$vibestack:principle-laziness-protocol` (Codex)

When a simple fix starts to spread across files, look for a decision the code makes in several places. Have the agent make that decision once and pass the result to the callers that need it.

> Three views decide whether to show the export button. Compute that once and pass each view a boolean. Keep the rest of the views as they are.

[All skills](README.md) · [Skill instructions](../skills/principle-laziness-protocol/SKILL.md)

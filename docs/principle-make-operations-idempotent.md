# Make retries safe

`/vibestack:principle-make-operations-idempotent` (Claude Code) · `$vibestack:principle-make-operations-idempotent` (Codex)

For a command that can stop halfway through, design each run to inspect the current state and finish only what's missing. Check what happens after a crash at each step and after a second successful run.

> Make the importer safe to restart if it crashes after writing a batch but before saving its progress. Show that each record appears exactly once.

[All skills](README.md) · [Skill instructions](../skills/principle-make-operations-idempotent/SKILL.md)

# Give concurrent writers separate storage

`/vibestack:principle-separate-before-serializing-shared-state` (Claude Code) · `$vibestack:principle-separate-before-serializing-shared-state` (Codex)

When workers overwrite each other's updates, check whether they need to write to the same place. You can often combine independent results when you read them. If all updates must go to one file, use a lock or a single writer.

> Each test worker updates the same coverage file. Give each worker its own file and combine them when the report runs.

[All skills](README.md) · [Skill instructions](../skills/principle-separate-before-serializing-shared-state/SKILL.md)

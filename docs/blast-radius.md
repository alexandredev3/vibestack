# Check what could break outside a diff

`/vibestack:blast-radius` (Claude Code) · `$vibestack:blast-radius` (Codex)

Use this when a small change could affect code you didn't touch. The agent traces downstream behavior and runs a test or script against the real code to check the assumption that makes the change safe. The report separates confirmed risks from cases it ruled out and flags anything it couldn't prove.

> We now omit empty arrays from the API response. Check what the mobile client shows when a user removes the last item.

[All skills](README.md) · [Skill instructions](../skills/blast-radius/SKILL.md)

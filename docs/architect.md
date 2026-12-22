# Decide where new code belongs

`/vibestack:architect` (Claude Code) · `$vibestack:architect` (Codex)

When several modules could own the same state, ask `architect` to trace the affected code before you commit to an API. It sketches two designs and recommends one based on who owns each piece of state and what callers need to know.

> Both the upload queue and the HTTP client retry failed requests. Sketch an API that gives one of them control over retries. Stop at the design.

[All skills](README.md) · [Skill instructions](../skills/architect/SKILL.md)

# Fix a bug with a failing test

`/vibestack:tdd` (Claude Code) · `$vibestack:tdd` (Codex)

Use this when you can reproduce a bug with a small local test. The agent writes the test, confirms it fails for the right reason, then fixes the bug and reruns it. If a test needs too much setup, the agent explains why and uses the closest practical check.

> The CSV reader drops the last row when the file ends without a newline. Add a regression test and show me the result before and after the fix.

[All skills](README.md) · [Skill instructions](../skills/tdd/SKILL.md)

# Remove unnecessary comments before review

`/vibestack:no-comments` (Claude Code) · `$vibestack:no-comments` (Codex)

Name the files or diff you want to clean up. A fresh reviewer deletes comments directly, with exceptions such as license headers and public API contracts. The agent can also edit the code to fix problems the comments or suppressions hid.

> Clean up comments in the CSV parser. Keep all edits inside `src/csv/`.

If a comment describes a rule your code could enforce, the agent asks before adding a check. If you decline, it still deletes the comment and reports the unenforced rule.

[All skills](README.md) · [Skill instructions](../skills/no-comments/SKILL.md)

# Turn a guarantee into a repeatable check

`/vibestack:create-formal-verification-skill` (Claude Code) · `$vibestack:create-formal-verification-skill` (Codex)

Name a rule the code must always obey. For a race condition, the agent can use a model checker to explore every order of events within a chosen bound. It explains what the check covers, saves it as a project skill, and runs it against deliberately broken code to confirm it catches the bug.

> Can two workers claim the same job if one times out and retries? Make a check we can rerun whenever the queue changes.

After a refactor, [check that the verification still matches the code](maintain-formal-verification-skill.md).

[All skills](README.md) · [Skill instructions](../skills/create-formal-verification-skill/SKILL.md)

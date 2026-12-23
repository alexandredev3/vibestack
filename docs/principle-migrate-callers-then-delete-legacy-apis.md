# Retire an internal API in one change

`/vibestack:principle-migrate-callers-then-delete-legacy-apis` (Claude Code) · `$vibestack:principle-migrate-callers-then-delete-legacy-apis` (Codex)

First check whether anyone outside the project depends on the old API. If you can move all callers together, the agent can retire the old API in the same change and update the tests to cover the new contract.

> Check who still uses the old cache constructor. If every caller lives in this repo, move them to the new one and delete the old signature.

[All skills](README.md) · [Skill instructions](../skills/principle-migrate-callers-then-delete-legacy-apis/SKILL.md)

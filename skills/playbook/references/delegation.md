# Delegation

Use the host's native delegation tools when available and permitted. Check what this session actually supports before choosing models or assigning work. Never assume a particular tool name or argument.

## Workers

- Start a fresh worker for each independent task. Give it the goal, scope, absolute paths to the inputs, checks and expected result. Resume one only for state it still owns, such as an uncommitted checkout or running process.
- For a named role, use the registered subagent if available. In Claude Code the names are `vibestack:playbook-agent` and `vibestack:comment-sicko`. Otherwise give a fresh worker the absolute path to the role file indicated by the skill. Have it follow the Markdown body. The YAML configures native registration.
- Read-only workers can share a checkout. Give parallel writers separate worktrees at the requested base or distinct output files or directories for standalone artifacts. With no isolation, serialize changes to shared files. Never switch branches underneath another worker. If a task needs independent copies of the same starting state, require that isolation before starting.
- Respect concurrency limits. Wait for results, inspect the evidence and own the final report. If delegation is unavailable, do ordinary work directly and say which steps ran locally. When the task requires independent workers, isolation or a different model family, report the missing capability. Never count your own work as an independent check.

## Model preferences

Inherit the parent model and reasoning level by default. Omit model and effort arguments for `inherit-parent` or `auto`. No setup is required.

For saved preferences read `~/.config/vibestack/models/<host>.md` once per run. Use `claude-code`, `codex`, `cursor` or `antigravity` for those clients. For other clients use the lowercase product name with spaces replaced by hyphens. If the host is unknown, inherit. Only in Claude Code, if its file is missing, honor the legacy `~/.claude/rules/vibestack-models.md`.

Read the matching role line in that file. [Setup](../../setup-vibestack/SKILL.md) documents the format. Feature and refactoring share the `feature, refactoring` line. Verification and routine edits use `swarm workers`. Other judgment and writing use `judgment and prose`. A missing role inherits.

- Pass a configured model and optional effort only through supported host fields. If a saved choice is unavailable, say so and inherit. An explicit user choice takes precedence. Report unsupported requests before starting that work.
- For `arena runners` and `interrogate reviewers`, use one fresh worker per comma-separated entry, including repeated entries. Default to three inheriting workers. Report actual model diversity.
- For a cross-family judge, use the first available model from `arena cross-judge pool` known to be outside the author's family. Without a configured pool, use a verified alternative if available and permitted. If you cannot verify the difference, skip that check and report the gap.

# Delegation

Use the host's native delegation tools when available and permitted. Check what this session actually supports before choosing models or assigning work. Never assume a particular tool name or argument.

## Workers

- Start a fresh worker for each independent task. Give it the goal, scope, absolute paths to the inputs, checks and expected result. Resume one only for state it still owns, such as an uncommitted checkout or running process.
- For a named role, use the registered subagent if available. In Claude Code the names are `vibestack:playbook-agent` and `vibestack:comment-sicko`. Otherwise give a fresh worker the absolute path to the role file indicated by the skill. Have it follow the Markdown body. The YAML configures native registration.
- Workers can share a checkout for read-only inspection. Give parallel writers separate worktrees at the requested base or distinct output files or directories for standalone artifacts. With no isolation, serialize changes to shared files. Never switch branches underneath another worker. If a task needs independent copies of the same starting state, require that isolation before starting.
- Respect concurrency limits. Wait for results, inspect the evidence and own the final report. If delegation is unavailable, do ordinary work directly and say which steps ran locally. When the task requires independent workers, isolation or a different model family, report the missing capability. Never count your own work as an independent check.

## Model preferences

Inherit the parent model and reasoning level by default. Omit model and effort arguments for `inherit-parent` or `auto`. No setup is required.

For saved preferences read `~/.config/vibestack/models/<host>.md` once per run. Use `claude-code`, `codex`, `cursor` or `antigravity` for those clients. For other clients use the lowercase product name with spaces replaced by hyphens. If the host is unknown, inherit.

In Claude Code, use `~/.claude/rules/vibestack-models.md` only if `claude-code.md` is missing. When `claude-code.md` exists, ignore all legacy role lines, even if Claude Code loaded them at startup.

Read the matching role line in the selected file. [Setup](../../setup-vibestack/SKILL.md) documents the format. Feature and refactoring share the `feature, refactoring` line. Verification and routine edits use `swarm workers`. Other judgment and writing use `judgment and prose`. A missing role inherits.

- Pass a configured model and optional effort only through supported host fields. If a saved choice is unavailable, say so and inherit except for cross-family reviews below. An explicit user choice takes precedence. Report unsupported requests before starting that work.
- For `arena runners` and `interrogate reviewers`, use one fresh worker per comma-separated entry, including repeated entries. Default to three inheriting workers. Report actual model diversity.

## Cross-family reviews

Arena's judge must come from a different family than the parent picking the winner. For a stack or audit trail, the reviewer must come from a different family than the model that did the work. In Claude Code, `opus`, `sonnet`, `haiku` and `fable` count as separate families. Changing only the version or reasoning level keeps the same family.

Try the `arena cross-judge pool` in order. Without a configured pool, choose from the models the host permits. Claude Code's automatic choices start with `opus`, then `sonnet`. Skip inherited entries and any model whose family you cannot verify is different. If the host rejects a choice, try the next eligible model. If none works, report why the review did not run.

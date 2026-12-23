# Split work across agents

`/vibestack:swarm` (Claude Code) · `$vibestack:swarm` (Codex)

Divide a task into independent checks or have workers race to solve the same problem. Tell them what counts as a pass. You get one report showing what each worker checked, the issues they found and any gaps in coverage.

> Check every package under `packages/` for broken links in its README. Give each worker a package and list the broken links by file.

Without workers, the agent can run separate checks in sequence. A race requires independent workers.

[All skills](README.md) · [Skill instructions](../skills/swarm/SKILL.md)

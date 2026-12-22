# Decide whether to split a pull request

`/vibestack:big-bang-merge` (Claude Code) · `$vibestack:big-bang-merge` (Codex)

Start from a plan or the current branch's committed changes. The agent proposes a stack only if each part can ship and roll back separately. The proposal shows which files go in each PR and the merge order.

> This branch renames an API field and updates the web client. Can we ship the rename in stages without breaking older clients?

Approving the proposal lets the agent create branches, run checks, commit, push and open draft PRs on GitHub or draft MRs on GitLab.

[All skills](README.md) · [Skill instructions](../skills/big-bang-merge/SKILL.md)

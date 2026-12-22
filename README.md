# Vibestack

Vibestack bundles engineering skills for coding agents. Use [`playbook`](docs/playbook.md) to take a task from investigation through verification, [`swarm`](docs/swarm.md) to split independent work, or [`pr-brief`](docs/pr-brief.md) to understand a pull request before reviewing it.

AI agents write a lot of slop code, and more throughput doesn't fix that. As [poteto](https://x.com/poteto) puts it, "if you want to go fast, go deep first." Vibestack helps you write less code and better code.

Browse the [skill guide](docs/README.md) by task for example prompts and commands for Claude Code and Codex.

## Install from a clone

Run the commands for your agent from the root of this repository. Start a new session in the project you want to work on.

### Claude Code

```bash
claude plugin marketplace add "$PWD"
claude plugin install vibestack@vibestack
```

```text
/vibestack:playbook-help Which skill should I use to investigate a regression?
```

### Codex

```bash
codex plugin marketplace add "$PWD"
codex plugin add vibestack@vibestack
```

```text
$vibestack:playbook-help Which skill should I use to investigate a regression?
```

### Other agents

Vibestack ships a standard [Agent Plugins](https://agent-plugins.org/) manifest at the repository root. Install the whole directory through your client's plugin manager. Skills read sibling skills, reference files and scripts by relative path. Copying an individual `SKILL.md` can break those links.

See [setup](docs/setup.md) for model preferences, host capabilities and local development.

## Credits

Vibestack started as a Claude Code port of [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan ([poteto](https://x.com/poteto)). Most of what's here comes from pstack, including the playbooks, the principles, and the "go deep first" approach.

The `humanizer` skill comes from [humanizer](https://github.com/blader/humanizer) by Siqi Chen, version 3.0.0, under the MIT license in [skills/humanizer/LICENSE](skills/humanizer/LICENSE).

In Vibestack, `setup-pstack` is `setup-vibestack`, `poteto-mode` is `playbook`, `poteto-help` is `playbook-help`, and `poteto-agent` is `playbook-agent`.

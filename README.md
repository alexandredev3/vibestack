# Vibestack

Vibestack started as a Claude Code port of [pstack](https://github.com/cursor/plugins/tree/main/pstack). See [credits](#credits).

AI agents write a lot of slop code, and more throughput doesn't fix that. As [poteto](https://x.com/poteto) puts it, "if you want to go fast, go deep first." Vibestack helps you write less code and better code.

Depth is also what makes parallel agents safe. Once you trust one agent to write good, verifiable code, you can start several with `playbook` and expect each one to apply the same engineering principles.

## Install

```bash
claude plugin marketplace add ~/www/vibestack
claude plugin install vibestack@vibestack-local
```

Or run `/plugin` inside a session and install it from the menu.

Claude Code reads the plugin straight from this folder, so your edits take effect at the next session start, or after you run `/reload-plugins` in a session.

Claude Code prefixes plugin commands and agents, so every skill is `/vibestack:<name>` and the agents are `vibestack:playbook-agent` and `vibestack:comment-sicko`. `/vibestack:setup-vibestack` writes your model choices to `~/.claude/rules/vibestack-models.md`. If a step needs a feature Claude Code lacks, Vibestack skips it with a one-line note.

## Credits

Vibestack is based on [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan ([poteto](https://x.com/poteto)). Most of what's here comes from pstack, including the playbooks, the principles, and the "go deep first" approach.

The `humanizer` skill comes from [humanizer](https://github.com/blader/humanizer) by Siqi Chen, version 3.0.0, under the MIT license in `skills/humanizer/LICENSE`.

The port changed a few things:

- It runs as a native Claude Code plugin, with no adapter or translation step.
- The plugin is renamed `vibestack`, so commands are `/vibestack:<name>`, and `setup-pstack` is now `setup-vibestack`.
- `poteto-mode` is now `playbook`, `poteto-help` is now `playbook-help`, and `poteto-agent` is now `playbook-agent`.

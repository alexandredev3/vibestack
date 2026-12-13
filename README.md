# Vibestack

Vibestack started as a Claude Code port of [pstack](https://github.com/cursor/plugins/tree/main/pstack). See [credits](#credits).

AI agents write a lot of slop code, and more throughput doesn't fix that. As [poteto](https://x.com/poteto) puts it, "if you want to go fast, go deep first." Vibestack helps you write less code and better code.

Depth is also what makes parallel agents safe. Once you trust one agent to write good, verifiable code, you can start several with `playbook` and expect each one to apply the same engineering principles.

## Install

Vibestack is one plugin with a manifest for each agent it supports: Claude Code, Codex, Cursor, and Antigravity. Install it for the agents you use.

### Claude Code

```bash
claude plugin marketplace add alexandredev3/vibestack
claude plugin install vibestack@vibestack
```

Or run `/plugin` inside a session and install it from the menu. To update, run `claude plugin marketplace update vibestack`, then `claude plugin update vibestack@vibestack`, and restart Claude Code.

### Codex

```bash
codex plugin marketplace add alexandredev3/vibestack
codex plugin add vibestack@vibestack
```

To update, run `codex plugin marketplace upgrade vibestack`, then `codex plugin remove vibestack@vibestack` and add the plugin again.

### Cursor

The Cursor editor loads any plugin folder under `~/.cursor/plugins/local/`, so clone vibestack there:

```bash
git clone https://github.com/alexandredev3/vibestack ~/.cursor/plugins/local/vibestack
```

Then run **Developer: Reload Window**. The Cursor CLI doesn't read that folder, so start it with `cursor-agent --plugin-dir ~/.cursor/plugins/local/vibestack`. To update, run `git pull` in that folder and reload the window.

### Antigravity

```bash
agy plugin install https://github.com/alexandredev3/vibestack
```

Antigravity's docs list no update command. To update, run `agy plugin uninstall vibestack`, then install it again.

## Run a skill

Each agent names plugin skills its own way. These docs write a skill as `/<name>`, so type it the way your agent does:

| Agent | Type |
|---|---|
| Claude Code | `/vibestack:<name>` |
| Codex | `$vibestack:<name>` |
| Cursor, Antigravity | `/<name>` |

Claude Code also prefixes the two subagents, so they're `vibestack:playbook-agent` and `vibestack:comment-sicko` there.

`/setup-vibestack` saves your model choices for the agent you run it in, to `~/.config/vibestack/models/<agent>.md`, such as `claude-code.md` or `cursor.md`. Each agent keeps its own file, since each runs different models.

The skills still assume Claude Code in places. They start subagents with its Agent tool, pick Claude models per role, and read its chat transcripts, so those steps may not work in other agents yet.

## Work on vibestack

### Install from a clone

To try your own edits, install vibestack from a clone instead of from GitHub. Remove the GitHub install and its marketplace first, since both copies are named `vibestack`. The commands below assume a clone at `~/vibestack`.

| Agent | Install | Pick up an edit |
|---|---|---|
| Claude Code | `claude plugin marketplace add ~/vibestack`, then `claude plugin install vibestack@vibestack` | Start a new session or run `/reload-plugins`. Claude Code reads the folder directly. |
| Codex | `codex plugin marketplace add ~/vibestack`, then `codex plugin add vibestack@vibestack` | Remove the plugin and add it again, since Codex runs a copy. |
| Cursor | Edit the clone from [the Cursor install](#cursor), or start the CLI with `cursor-agent --plugin-dir ~/vibestack`. | Reload the window, or restart the CLI. |
| Antigravity | `agy plugin install ~/vibestack` | Uninstall the plugin and install it again, since Antigravity runs a copy. |

### Keep the manifests in step

`.claude-plugin/plugin.json` holds the plugin's name, version, and description. After you change one of those, add or rename a skill, or hide or show one, run:

```bash
node scripts/sync-packaging.mjs
```

It copies those fields into the Codex, Cursor, and Antigravity manifests. It also writes `agents/openai.yaml` into each skill that sets `disable-model-invocation: true`, because Codex ignores that key and hides a skill only through this file. It fails when a skill's `name` doesn't match its folder, or when skill text uses `${CLAUDE_SKILL_DIR}` or a `/vibestack:` command, since only Claude Code understands those. Add `--check` to report without writing anything.

## Credits

Vibestack is based on [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan ([poteto](https://x.com/poteto)). Most of what's here comes from pstack, including the playbooks, the principles, and the "go deep first" approach.

The `humanizer` skill comes from [humanizer](https://github.com/blader/humanizer) by Siqi Chen, version 3.0.0, under the MIT license in `skills/humanizer/LICENSE`.

The port changed a few things:

- It ships one plugin folder for Claude Code, Codex, Cursor, and Antigravity, with no adapter or generated copy.
- The plugin is renamed `vibestack`, and `setup-pstack` is now `setup-vibestack`.
- `poteto-mode` is now `playbook`, `poteto-help` is now `playbook-help`, and `poteto-agent` is now `playbook-agent`.

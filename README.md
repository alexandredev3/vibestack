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

The editor and `cursor-agent` [load local plugins](https://cursor.com/docs/plugins#test-plugins-locally) from `~/.cursor/plugins/local/` when local imports are allowed. Clone vibestack there.

```bash
git clone https://github.com/alexandredev3/vibestack ~/.cursor/plugins/local/vibestack
```

Run **Developer: Reload Window** in the editor or restart `cursor-agent`. To update, run `git pull` in that folder and reload again.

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

If you accept setup's offer to generate a verification skill, it goes in the project's `.claude/skills/` for Claude Code or `.agents/skills/` for Codex, Cursor and Antigravity. Run that skill by its local name, such as `$verify-notes` in Codex or `/verify-notes` in Claude Code.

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

`.claude-plugin/plugin.json` holds the plugin's name, version, and description. [Bump the version for each release](https://code.claude.com/docs/en/plugins/host-marketplace#release-a-new-version) so Claude Code replaces cached installs.

Run `npm ci --prefix scripts` once after cloning and again when the lockfile changes. The YAML parser is only needed for development. After changing shared manifest fields or a skill's name or visibility, run the sync and its checks.

```bash
node scripts/sync-packaging.mjs
node scripts/sync-packaging.mjs --check
npm test --prefix scripts
```

The script copies the shared fields into the Codex, Cursor and Antigravity manifests and updates the plugin name in the marketplace entry. The marketplace keeps its own name. For skills with `disable-model-invocation: true`, the script writes the [Codex invocation policy](https://learn.chatgpt.com/docs/build-skills#optional-metadata) to `agents/openai.yaml`. It also checks skill names against their folders and flags Claude-specific paths and commands in skill text. Use `--check` to report differences without writing.

Antigravity loads the first 24,000 bytes of each skill body. Move longer examples into `references/` and link them from the skill. Use [Antigravity tool names](https://antigravity.google/docs/subagents/#frontmatter-configuration-yaml) in YAML lists under `agents/`. Claude Code loads its own tool list for `comment-sicko` from `.claude-plugin/agents/`. When adding an agent, include its path in the [Claude manifest](https://code.claude.com/docs/en/plugins/manifest-reference#path-only-fields).

## Credits

Vibestack is based on [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan ([poteto](https://x.com/poteto)). Most of what's here comes from pstack, including the playbooks, the principles, and the "go deep first" approach.

The `humanizer` skill comes from [humanizer](https://github.com/blader/humanizer) by Siqi Chen, version 3.0.0, under the MIT license in `skills/humanizer/LICENSE`.

The port changed a few things:

- It ships one plugin folder for Claude Code, Codex, Cursor, and Antigravity, with no adapter or generated copy.
- The plugin is renamed `vibestack`, and `setup-pstack` is now `setup-vibestack`.
- `poteto-mode` is now `playbook`, `poteto-help` is now `playbook-help`, and `poteto-agent` is now `playbook-agent`.

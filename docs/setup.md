# Set up Vibestack

[Install from a clone](../README.md#install-from-a-clone), then open a project in a new session. Try the `swarm` command for your agent followed by “Check the README and tests for outdated installation instructions. Use two read-only workers.”

| Task | Claude Code | Codex |
|---|---|---|
| [Choose a workflow](playbook-help.md) | `/vibestack:playbook-help` | `$vibestack:playbook-help` |
| [Run a task](playbook.md) | `/vibestack:playbook` | `$vibestack:playbook` |
| [Split work](swarm.md) | `/vibestack:swarm` | `$vibestack:swarm` |
| [Brief a PR](pr-brief.md) | `/vibestack:pr-brief 42` | `$vibestack:pr-brief 42` |
| [Configure models](setup-vibestack.md) | `/vibestack:setup-vibestack` | `$vibestack:setup-vibestack` |

Only [`grill-me`](grill-me.md), [`humanizer`](humanizer.md) and [`setup-vibestack`](setup-vibestack.md) allow automatic invocation in Claude Code and Codex. Call [other skills](README.md) explicitly. Playbooks read the steps they need directly from the installed package.

## What depends on the host

- **Models.** Workers inherit the parent model and reasoning level. Optional [setup](../skills/setup-vibestack/SKILL.md) saves per-role overrides in `~/.config/vibestack/models/<host>.md`, for example `codex.md` or `claude-code.md`.
- **Delegation.** Claude Code registers `vibestack:playbook-agent` and `vibestack:comment-sicko`. Other hosts can pass the same role files to fresh workers. With no workers, `swarm` can cover slices in sequence and `pr-brief` can run both analyses locally. Races, independent reviews and checks requiring different model families need those capabilities. See [delegation](../skills/playbook/references/delegation.md).
- **History.** [History-based skills](../skills/playbook/references/history.md) use evidence from identified sessions on the current host. If the relevant history is unavailable, they report the gap. You can supply a transcript or handoff.
- **Tools.** Some workflows need external tools. For example, `pr-brief` needs Git and an authenticated forge CLI, and `make-bot-ui` targets Claude Code routines.

Other [Agent Plugins clients](https://agent-plugins.org/compatible-clients) control their own installation, skill names and permissions. Check the installed skill list and test a read-only task before depending on a workflow.

## Upgrading from the old Claude Code rule

Roles without an override now inherit the parent model and reasoning level. Code, prose and judgment previously defaulted to `opus xhigh`. The `arena` and `interrogate` panels still start three workers by default, but all three now inherit the parent model. To keep the previous mix of `fable high`, `opus high` and `sonnet high`, set `arena runners` and `interrogate reviewers` explicitly in [setup](../skills/setup-vibestack/SKILL.md) if your host supports those choices.

Vibestack uses `~/.claude/rules/vibestack-models.md` only when `claude-code.md` is missing. Setup leaves the old rule intact. Claude Code can still [load it at startup](https://code.claude.com/docs/en/memory#user-level-rules), so conflicting choices may reach the same session. After verifying your settings in `claude-code.md`, move the old file outside `~/.claude/rules/` and start a new session.

## Work on the plugin

Edit the shared `skills/` tree. The root [manifest](../plugin.json) describes the portable package. The [Claude manifest](../.claude-plugin/plugin.json) registers the two role files alongside their skills. Keep the name, version and description in sync. Both CLIs can use the same [marketplace](../.claude-plugin/marketplace.json).

For a manual skill, set `disable-model-invocation: true` in its frontmatter and include [the Codex policy file](../skills/playbook/agents/openai.yaml) in its `agents/` folder. [Codex reads this policy](https://learn.chatgpt.com/docs/build-skills#optional-metadata) to control implicit invocation.

Run the package checks with Bun 1.3 or later. They need no dependency install.

```bash
bun test scripts/portability.test.ts
claude plugin validate .
```

For a local marketplace, Claude Code reads the folder directly. Run `/reload-plugins` after edits. Codex caches a copy. To refresh it, run `codex plugin remove vibestack@vibestack` followed by `codex plugin add vibestack@vibestack`, then start a new session.

Verify a change from a different project directory. Ask `playbook` to trace a function without editing, `swarm` to divide two read-only checks, and `pr-brief` to brief a known pull request. Check that each skill finds its siblings and reports unsupported capabilities. To exercise the brief without accessing a forge, run `bash skills/pr-brief/scripts/test.sh` from this repo with a supported [TypeScript runtime](../skills/pr-brief/scripts/node-ts).

### Check the statechart backend

[Statechart](../skills/statechart/SKILL.md) runs the pinned `tla` npm package on Node 22.18 to 22.x or Node 23.6 or later. The default tests compare its charts, reports and exit codes with the committed Java TLC results.

```sh
cd skills/statechart/scripts
npm ci --ignore-scripts
npm test
```

For an independent comparison, install a JDK (11 or later) and download [tla2tools.jar v1.7.4](https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar). From the same directory, run the suite with the path to the JAR.

```sh
TLA2TOOLS=/absolute/path/to/tla2tools.jar npm test
```

This adds Java checks for generated models and configuration files and uses Java for direct TLC comparisons. Set `JAVA` to the Java executable if it is outside `PATH`. Both variables apply only to tests. The statechart command still runs TypeScript.

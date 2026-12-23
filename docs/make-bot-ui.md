# Start a Claude Code routine from a button

`/vibestack:make-bot-ui` (Claude Code) · `$vibestack:make-bot-ui` (Codex)

Describe the buttons and what each should send. The agent builds a page and a local server that calls a Claude Code routine's API trigger. Each successful call starts a cloud session with access to the routine's repositories and connectors.

> Build a page I can open over Tailscale. Let me pick a repository and start a routine that summarizes its failing builds.

You create the routine and put its token in the server config. Keep the token out of chat. The server listens on all network interfaces.

[All skills](README.md) · [Skill instructions](../skills/make-bot-ui/SKILL.md)

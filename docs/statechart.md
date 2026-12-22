# Draw a flow and check its rules

`/vibestack:statechart` (Claude Code) · `$vibestack:statechart` (Codex)

Describe a flow and its rules. The agent checks a TLA+ model and draws a Mermaid diagram. The report shows the shortest path to each violation it finds. For models with more than 500 states, you get a diagram only for paths that break a rule.

> Map what shoppers see if they cancel during payment. Can they see an order confirmation after we tell them the order was canceled?

The checker requires Node 22.18 to 22.x or Node 23.6 or later. The first run may need network access to install dependencies with npm.

[All skills](README.md) · [Skill instructions](../skills/statechart/SKILL.md)

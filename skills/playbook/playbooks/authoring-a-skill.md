### Authoring or modifying a skill

**You own the skill's voice.**

1. Use `skill-creator` if the host provides it. Otherwise follow the repo's existing skill layout. For a new project skill, use the project's configured skills directory (`.claude/skills/` by default in Claude Code, `.agents/skills/` in Codex). Keep the instructions, examples, and scripts together in the skill's folder.
2. Check that `SKILL.md` has YAML frontmatter with a `name` matching the folder and a `description` that says when to use it. Resolve links and scripts relative to the skill folder and verify that the host discovers the skill if it can list skills.
3. Test cases if structural. Skip if subjective.
4. Run **Opening a PR**.

When in doubt, delete. Keep only prose that changes a decision. Tell it to do the thing and skip the reason. Explain only when the rule is confusing without one. Match tone to scope. Point at structural sources (types, READMEs, config) per the **encode-lessons-in-structure** principle skill. Delegate to other skills by path. Don't restate. A workflow you keep hitting but isn't captured → propose a new skill.

**Reply:** summary of the skill, key design decisions, validation notes.

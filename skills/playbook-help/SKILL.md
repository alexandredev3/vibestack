---
name: playbook-help
description: Guides users through vibestack setup, /vibestack:playbook, and picking the skill, playbook, or principle for a task. Type /vibestack:playbook-help with a question.
disable-model-invocation: true
---

# Playbook help

Answer the user's question about vibestack, hand them a prompt they can send, and link the file the answer came from. For a help question, don't start the work. The user asked how, and a vibestack run spends real tokens, so let them send the prompt.

Other vibestack skills named here, in bold or as `/vibestack:<name>`, live at `${CLAUDE_SKILL_DIR}/../<name>/SKILL.md`. A principle skill's folder adds the `principle-` prefix. Read and follow that file when a step names one, since the Skill tool can't load them.

A message that asks for work, such as "use vibestack to fix this bug", is not a help question. Read [`playbook`](../playbook/SKILL.md), do the work under it, and mention once that starting each new task with `/vibestack:playbook` keeps it on.

This file maps questions to the skills that hold the answers. Those files own the details. Read the file you route to before you quote it, and trust it when it disagrees with this map. The links here are relative to this skill's folder. The plugin root is `${CLAUDE_SKILL_DIR}/../..`. Give the user the file's absolute local path, the plugin root followed by the file's path from it, with the `..` parts resolved.

## Find out what they need

Infer the need from the message and the conversation. A named situation, such as "which skill reviews a PR?", goes straight to its section. If the need is still unclear, ask one multiple-choice question with these options, then answer only the section they pick:

- Get set up
- Start a task with `/vibestack:playbook`
- Pick a skill for a situation
- Fix a run that went wrong
- Make vibestack my own

Check the state that changes the answer, and mention it only when it does:

- No `~/.claude/rules/vibestack-models.md` means `/vibestack:setup-vibestack` hasn't run for this user, so every role uses its default model.
- No `verify-*` skill or other app harness in the project means agents have no scripted way to drive the app. Mention `/vibestack:create-verification-skill` when the question is about proving a change works.
- No formal verification skill in the project means no property is checked past what tests reach. Mention `/vibestack:create-formal-verification-skill` when the question is about a race, an invariant, or another case tests rarely hit. When one exists and the code it covers changed after the commit it records as last in sync, mention `/vibestack:maintain-formal-verification-skill` if the question touches that code.

When the model rule is missing and it matters, ask whether the user wants to pick a model for each role and a reasoning budget now. It matters when the user is new, the question is about setup or cost, or the answer depends on which models run. Ask at most once per chat. If the need is also unclear, ask both questions together. Offer two choices:

- Now: give them `/vibestack:setup-vibestack` to type, and answer their question too.
- Later: answer their question, and add one line saying every role keeps its default model until they run `/vibestack:setup-vibestack`.

## Get set up

1. Install from a terminal with `claude plugin marketplace add ~/www/vibestack`, then `claude plugin install vibestack@vibestack`. Inside a session, `/plugin` does the same from a menu.
2. Run [`/vibestack:setup-vibestack`](../setup-vibestack/SKILL.md). It asks for a reasoning budget, maps a model to each role, and writes a rule to `~/.claude/rules/vibestack-models.md`. The rule applies to new chats. Then it offers once each to generate a verification skill and a formal verification skill for the project, unless the project already has one.
3. Start a real task with `/vibestack:playbook`, a goal, and a check that can pass or fail.

Installing changes nothing until the user invokes a skill. Only `/vibestack:setup-vibestack` loads from the user's words. The [README](../../README.md) and the [setup doc](../../docs/setup.md) have the details. Offer to word their first prompt with them, per [`references/prompting.md`](references/prompting.md).

If cost is the worry, say where the tokens go and how to spend fewer. vibestack spends extra tokens on subagents and review panels. Rerun `/vibestack:setup-vibestack` and pick a smaller budget or cheaper models. A role set to `inherit-parent` runs on the chat's model, which saves tokens when the chat runs on a cheaper model. A shorter panel list runs fewer subagents, one for each entry. Save `/vibestack:playbook` for work that needs rigor.

Other tools can read the skills, because they use the Agent Skills format. But most workflow skills, including `/vibestack:playbook`, `/vibestack:how`, and `/vibestack:teach`, spawn Claude Code subagents, some with per-role models, and `/loop` is a Claude Code feature, so those parts may not work there.

## Start a task with `/vibestack:playbook`

`/vibestack:playbook` matches the task to a playbook, copies the playbook's steps into the todo list, and runs the other skills as the steps need them. A good prompt states the goal and how to tell it's done. It doesn't list skills, because a hand-written sequence tends to drop or reorder steps the playbook would keep. Read [`references/prompting.md`](references/prompting.md) before you help word one.

A skill invoked with `/vibestack:playbook` stays in the conversation until context is compacted. Start each new task, or resume after compaction, with `/vibestack:playbook` again.

Link [Claude Code's skills docs](https://code.claude.com/docs/en/skills#skill-content-lifecycle) when this comes up. Mid-chat, "new task" makes the mode match a fresh playbook. `/vibestack:playbook` already uses `playbook-agent` for the subagents its playbook steps spawn. To get the same style from a subagent of your own, spawn it with `subagent_type: "vibestack:playbook-agent"`.

## Pick a skill

The default answer is `/vibestack:playbook`, which runs most of the others when its steps need them. Name a skill directly when the user wants more or less of something than the playbook gives. Read the skill before you recommend it, and give one example prompt.

| The user wants to | Skill |
|---|---|
| Do any non-trivial task with rigor | [`/vibestack:playbook`](../playbook/SKILL.md) |
| Check that the agent understood their goal and the problem before it starts | [`/vibestack:in-your-own-words`](../in-your-own-words/SKILL.md) |
| Get a prompt rewritten deeper, not bigger, before sending it: what a top professional would add, their raw material and methods, and an outside check. It returns the prompt and doesn't do the task | [`/vibestack:sharpen`](../sharpen/SKILL.md) |
| Get grilled on a plan or design in rounds of numbered questions, each with a recommended answer, until every open decision is settled, and have it built as draft PRs/MRs only when they ask to implement it | [`/vibestack:grill-me`](../grill-me/SKILL.md) |
| Check whether a plan or branch is too big for one PR/MR, and split it into a stack of draft PRs/MRs only when it is | [`/vibestack:big-bang-merge`](../big-bang-merge/SKILL.md) |
| Know how code works now, or where new code should live | [`/vibestack:how`](../how/SKILL.md) |
| Know why code is shaped this way, or where a number came from | [`/vibestack:why`](../why/SKILL.md) |
| Understand a change or subsystem, explained plainly | [`/vibestack:teach`](../teach/SKILL.md) |
| Catch up on their own recent work on a topic | [`/vibestack:recall`](../recall/SKILL.md) |
| Catch up on what changed in this chat since their last message, in plain words and small visuals, with every item waiting on them listed and decidable from the reply alone | [`/vibestack:ketchup`](../ketchup/SKILL.md) |
| Catch up like `/vibestack:ketchup`, in a short subtitled video of slides, with the waiting calls as text under it | [`/vibestack:ketchup-video`](../ketchup-video/SKILL.md) |
| Know what a small diff could break outside itself | [`/vibestack:blast-radius`](../blast-radius/SKILL.md) |
| Get briefed on a teammate's PR/MR before reviewing it: what lands, why, what it touches, what could break, and the debt it adds, with diagrams and nothing posted | [`/vibestack:pr-triage`](../pr-triage/SKILL.md) |
| Settle types and module shape before code that crosses a function boundary | [`/vibestack:architect`](../architect/SKILL.md) |
| Get several attempts at one brief, merged into the best one | [`/vibestack:arena`](../arena/SKILL.md) |
| Run parallel checks over slices, or race workers, in their own worktrees | [`/vibestack:swarm`](../swarm/SKILL.md) |
| Have different models review a diff and try to break it | [`/vibestack:interrogate`](../interrogate/SKILL.md) |
| Fix a bug test-first when a cheap local test exists | [`/vibestack:tdd`](../tdd/SKILL.md) |
| Apply TypeScript rules to `.ts` or `.tsx` work | [`/vibestack:typescript-best-practices`](../typescript-best-practices/SKILL.md) |
| Strip comments before review, using a reviewer that didn't write them | [`/vibestack:no-comments`](../no-comments/SKILL.md) |
| Clean AI tells out of prose | [`/vibestack:humanizer`](../humanizer/SKILL.md) |
| Write docs, an RFC, a README, a PR description, or a commit message to a standard | [`/vibestack:technical-writing`](../technical-writing/SKILL.md) |
| Hear the last reply again in plain words | [`/vibestack:bro`](../bro/SKILL.md) |
| Give agents a scripted way to drive the app and prove behavior | [`/vibestack:create-verification-skill`](../create-verification-skill/SKILL.md) |
| Bring a verification skill and its feature map back in line with the app | [`/vibestack:maintain-verification-skill`](../maintain-verification-skill/SKILL.md) |
| Formally verify a race, invariant, or other property that tests rarely reach | [`/vibestack:create-formal-verification-skill`](../create-formal-verification-skill/SKILL.md) |
| Bring a formal verification back in line after the code it covers changed, and learn whether a failure is drift or a bug | [`/vibestack:maintain-formal-verification-skill`](../maintain-formal-verification-skill/SKILL.md) |
| Show a PM or designer what the user sees as a chart checked by a TLA+ model, with the shortest path to each state that breaks a rule | [`/vibestack:statechart`](../statechart/SKILL.md) |
| Vet a performance number before reporting or acting on it | [`/vibestack:benchmark-checklist`](../benchmark-checklist/SKILL.md) |
| Run a large or cross-cutting change, or one to review after stepping away | [`/vibestack:figure-it-out`](../figure-it-out/SKILL.md) |
| Keep a decision log during a run, and review it afterward | [`/vibestack:show-me-your-work`](../show-me-your-work/SKILL.md) |
| Pick a model for each role and a reasoning budget | [`/vibestack:setup-vibestack`](../setup-vibestack/SKILL.md) |
| Turn their own working habits into a personal mode skill | [`/vibestack:automate-me`](../automate-me/SKILL.md) |
| Turn what a finished task taught into skill edits | [`/vibestack:reflect`](../reflect/SKILL.md) |
| Stop agents from repeating the same mistakes in this repo | [`/vibestack:correct`](../correct/SKILL.md) |
| Build a page whose buttons start a Claude Code scheduled task over its API trigger | [`/vibestack:make-bot-ui`](../make-bot-ui/SKILL.md) |
| Find their way around vibestack | `/vibestack:playbook-help` |

If a skill directory next to this one is missing from the table, read its frontmatter and route by its description. The `principle-*` directories are covered under principles below.

Close calls:

- `/vibestack:how` explains what the code does. `/vibestack:why` explains the reasons. `/vibestack:teach` runs one or both and explains the result plainly.
- `/vibestack:arena` gives every worker the same brief and merges the best parts. `/vibestack:swarm` splits work into slices or a race and returns one report.
- `/vibestack:interrogate` reviews the diff. `/vibestack:blast-radius` looks for breakage outside the diff and proves the one fact that makes the change safe.
- `/vibestack:pr-triage` briefs the user on someone else's PR/MR before they review it, reads only, and runs no code. Use `/vibestack:blast-radius` to prove one of its risks by running code, `/vibestack:teach` to understand an area in depth, and `/vibestack:interrogate` to try to break a diff.
- `/vibestack:recall` rebuilds context across recent chats. `/vibestack:ketchup` covers only this chat since the user's last message. Resuming one specific chat or branch is the Session pickup playbook.
- `/vibestack:figure-it-out` designs one rigorous run. The Autonomous run playbook drives one task to a finish condition.

Not in vibestack:

- `/loop`, `simplify`, and `run` are Claude Code built-ins. Steps use `simplify` to strip slop before a commit, and `run` to drive the app when the project has no `verify-*` skill.
- vibestack has no `/orchestrate` skill. If the slash menu shows `/orchestrate`, another plugin provides it.

## Playbooks and principles

Playbooks are step lists inside `/vibestack:playbook`, not skills, so they have no slash command. Inside `/vibestack:playbook`, describing the task picks one, and these phrases name one directly:

- "babysit this pr" or "check on pr 123" runs Babysit. It drives the PR to merge-ready and stops there. It doesn't merge unless the user asks to merge, land, or ship.
- "land the stack" runs Shipping.
- "take over this branch" runs Session pickup.
- "pause safely" runs Pause safely.
- "full autopilot on this queue" runs Autopilot-full. "autopilot, don't merge" runs Autopilot-stack.
- "run the eval playbook" runs Eval.

The Playbooks section of [`playbook`](../playbook/SKILL.md) lists every playbook.

vibestack has no planning skill. Claude Code's plan mode works alongside it. For work that spans phases or stacked PRs, asking `/vibestack:playbook` for a plan runs the [Multi-phase plan playbook](../playbook/playbooks/multi-phase-plan.md), which writes the plan and doesn't implement it. For a design question, the Prototype playbook or `/vibestack:architect` settles it in code first.

Principles are one-rule skills that `/vibestack:playbook` reads and cites in its replies. The user rarely invokes one. They steer with the names instead, as in "apply prove it works. show me the real output." Typing `/vibestack:principle-<name>` still loads one on demand. The principles index in [`playbook`](../playbook/SKILL.md) lists them.

## Fix a run that went wrong

| Symptom | Fix |
|---|---|
| The mode stopped applying after a few turns | Context was compacted, which can trim or drop the skill. Start each new task, or resume after compaction, with `/vibestack:playbook` again. |
| A question got treated as the next step of the last task | Say "new task", or say the turn doesn't need the mode. |
| A new model choice had no effect | The rule from `/vibestack:setup-vibestack` applies to new chats. Start one. |
| Runs cost more than expected | See the cost paragraph under Get set up. |
| A skill didn't load on its own | Only `/vibestack:setup-vibestack` loads from the user's words. The others load when the user types them or when `/vibestack:playbook` runs them, and it doesn't run every skill. |
| Parallel agents overwrote each other | Give each agent its own worktree. An Agent call with `isolation: "worktree"` does that. |
| An overnight run moved but finished nothing | `/loop` needs a check that can pass or fail, not a duration. |
| The reply claims success from a green build | Ask for the real command, flow, stored value, or profile. That's the prove-it-works principle. |

For a run that drifts, [`references/prompting.md`](references/prompting.md) has one-line steers.

## Make vibestack my own

- [`/vibestack:automate-me`](../automate-me/SKILL.md) drafts a personal mode skill from the user's own history, to use alongside `/vibestack:playbook`.
- [`/vibestack:reflect`](../reflect/SKILL.md) after a session turns its lessons into skill edits the user approves.
- `/vibestack:playbook write a skill for <workflow>` runs the authoring playbook. The eval playbook tests a skill change blind.
- Fix a misbehaving skill in its own PR, not inside the feature work where it went wrong.

## Reply

Lead with the answer. Give at most one example prompt in a code block, adapted from [`references/recipes.md`](references/recipes.md) when one fits, then the link to that file. Keep it short unless the user asked for the whole map.

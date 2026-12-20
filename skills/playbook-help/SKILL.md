---
name: playbook-help
description: Guides users through vibestack setup and choosing a skill, playbook, or principle for a task. Call it with a question.
disable-model-invocation: true
---

# Playbook help

Answer the user's question about vibestack, hand them a prompt they can send, and link the file the answer came from. For a help question, don't start the work. The user asked how, and a vibestack run spends real tokens, so let them send the prompt.

Read sibling skills at `../<name>/SKILL.md` relative to this file. For principles, prefix the folder name with `principle-`. Read the file you route to and trust it over this map. Resolve the links here from this folder and give the user the source file's absolute local path.

A message that asks for work, such as "use vibestack to fix this bug", goes straight to [`playbook`](../playbook/SKILL.md). Do the work under it and mention once how to start the next task with it.

## Give a prompt the user can run

This guide and its recipes use plain skill names. Use the syntax of the user's installation in every prompt you give them.

| Skill | Claude Code | Codex |
|---|---|---|
| Plugin skill | `/vibestack:<name>` | `$vibestack:<name>` |
| Project skill | `/verify-<app>` | `$verify-<app>` |

For other hosts or standalone installs, use the name and invocation shown in their skill list. If you can't verify the syntax, refer to the skill by name in a sentence.

## Find out what they need

Infer the need from the message and the conversation. A named situation, such as "which skill reviews a PR?", goes straight to its section. If the need is still unclear, ask one multiple-choice question with these options, then answer only the section they pick:

- Get set up
- Start a task with `playbook`
- Pick a skill for a situation
- Fix a run that went wrong
- Make vibestack my own

Check only the state that changes the answer.

- For questions about models or cost, check [delegation preferences](../playbook/references/delegation.md). Workers inherit the parent model by default. Offer `setup-vibestack` for overrides where the host supports them.
- For proof of an app change, look for a project `verify-*` skill or a harness. Suggest `create-verification-skill` if neither exists.
- For a race or invariant, check for an existing formal verification skill. Suggest `create-formal-verification-skill` if missing, or `maintain-formal-verification-skill` if the covered code changed after the last verified commit.

## Get set up

1. Read the [installation guide](../../README.md) and give the instructions for the user's host.
2. Start a task with `playbook`, a goal, and a check that can pass or fail. Offer to help word the first prompt using [`references/prompting.md`](references/prompting.md).
3. [`setup-vibestack`](../setup-vibestack/SKILL.md) is optional. Read it before explaining which choices the user can change.

If cost is the worry, explain that each worker or reviewer consumes tokens. Suggest a focused skill for a narrow task and a cheaper model for routine work if the host supports choosing one.

## Start a task with `playbook`

`playbook` matches the task to a playbook, copies the playbook's steps into the todo list, and runs the other skills as the steps need them. A good prompt states the goal and how to tell it's done. It doesn't list skills, because a hand-written sequence tends to drop or reorder steps the playbook would keep. Read [`references/prompting.md`](references/prompting.md) before you help word one.

Start each new task, or resume after compaction, with `playbook` again. Mid-chat, "new task" asks it to match a fresh playbook. For questions about delegating in the same style, follow the [delegation instructions](../playbook/references/delegation.md) for the current host.

## Pick a skill

The default answer is `playbook`, which runs most of the others when its steps need them. Name a skill directly when the user wants more or less of something than the playbook gives. Read the skill before you recommend it, and give one example prompt.

| The user wants to | Skill |
|---|---|
| Do any non-trivial task with rigor | [`playbook`](../playbook/SKILL.md) |
| Check that the agent understood their goal and the problem before it starts | [`in-your-own-words`](../in-your-own-words/SKILL.md) |
| Get a prompt rewritten deeper, not bigger, before sending it: what a top professional would add, their raw material and methods, and an outside check. It returns the prompt and doesn't do the task | [`sharpen`](../sharpen/SKILL.md) |
| Get grilled on a plan or design in rounds of numbered questions, each with a recommended answer, until every open decision is settled, and have it built as draft PRs/MRs only when they ask to implement it | [`grill-me`](../grill-me/SKILL.md) |
| Check whether a plan or branch is too big for one PR/MR, and split it into a stack of draft PRs/MRs only when it is | [`big-bang-merge`](../big-bang-merge/SKILL.md) |
| Know how code works now, or where new code should live | [`how`](../how/SKILL.md) |
| Know why code is shaped this way, or where a number came from | [`why`](../why/SKILL.md) |
| Understand a change or subsystem, explained plainly | [`teach`](../teach/SKILL.md) |
| Catch up on their own recent work on a topic | [`recall`](../recall/SKILL.md) |
| Catch up on what changed in this chat since their last message, in plain words and small visuals, with every item waiting on them listed and decidable from the reply alone | [`ketchup`](../ketchup/SKILL.md) |
| Catch up like `ketchup`, in a short subtitled video of slides, with the waiting calls as text under it | [`ketchup-video`](../ketchup-video/SKILL.md) |
| Know what a small diff could break outside itself | [`blast-radius`](../blast-radius/SKILL.md) |
| Get briefed on a teammate's PR/MR before reviewing it: what lands, why, what it touches, what could break, and the debt it adds, with diagrams and nothing posted | [`pr-brief`](../pr-brief/SKILL.md) |
| Settle types and module shape before code that crosses a function boundary | [`architect`](../architect/SKILL.md) |
| Get several attempts at one brief, merged into the best one | [`arena`](../arena/SKILL.md) |
| Run parallel checks over slices, or race workers, in their own worktrees | [`swarm`](../swarm/SKILL.md) |
| Have independent reviewers try to break a diff | [`interrogate`](../interrogate/SKILL.md) |
| Fix a bug test-first when a cheap local test exists | [`tdd`](../tdd/SKILL.md) |
| Apply TypeScript rules to `.ts` or `.tsx` work | [`typescript-best-practices`](../typescript-best-practices/SKILL.md) |
| Strip comments before review, using a reviewer that didn't write them | [`no-comments`](../no-comments/SKILL.md) |
| Clean AI tells out of prose | [`humanizer`](../humanizer/SKILL.md) |
| Write docs, an RFC, a README, a PR description, or a commit message to a standard | [`technical-writing`](../technical-writing/SKILL.md) |
| Hear the last reply again in plain words | [`bro`](../bro/SKILL.md) |
| Give agents a scripted way to drive the app and prove behavior | [`create-verification-skill`](../create-verification-skill/SKILL.md) |
| Bring a verification skill and its feature map back in line with the app | [`maintain-verification-skill`](../maintain-verification-skill/SKILL.md) |
| Formally verify a race, invariant, or other property that tests rarely reach | [`create-formal-verification-skill`](../create-formal-verification-skill/SKILL.md) |
| Bring a formal verification back in line after the code it covers changed, and learn whether a failure is drift or a bug | [`maintain-formal-verification-skill`](../maintain-formal-verification-skill/SKILL.md) |
| Show a PM or designer what the user sees as a chart checked by a TLA+ model, with the shortest path to each state that breaks a rule | [`statechart`](../statechart/SKILL.md) |
| Vet a performance number before reporting or acting on it | [`benchmark-checklist`](../benchmark-checklist/SKILL.md) |
| Run a large or cross-cutting change, or one to review after stepping away | [`figure-it-out`](../figure-it-out/SKILL.md) |
| Keep a decision log during a run, and review it afterward | [`show-me-your-work`](../show-me-your-work/SKILL.md) |
| Set model preferences for each role where supported | [`setup-vibestack`](../setup-vibestack/SKILL.md) |
| Turn their own working habits into a personal mode skill | [`automate-me`](../automate-me/SKILL.md) |
| Turn what a finished task taught into skill edits | [`reflect`](../reflect/SKILL.md) |
| Stop agents from repeating the same mistakes in this repo | [`correct`](../correct/SKILL.md) |
| Build a page whose buttons start a Claude Code scheduled task over its API trigger | [`make-bot-ui`](../make-bot-ui/SKILL.md) |
| Find their way around vibestack | `playbook-help` |

If a skill directory next to this one is missing from the table, read its frontmatter and route by its description. The `principle-*` directories are covered under principles below.

Close calls:

- `how` explains what the code does. `why` explains the reasons. `teach` runs one or both and explains the result plainly.
- `arena` gives every worker the same brief and merges the best parts. `swarm` splits work into slices or a race and returns one report.
- `interrogate` reviews the diff. `blast-radius` looks for breakage outside the diff and proves the one fact that makes the change safe.
- `pr-brief` briefs the user on someone else's PR/MR before they review it, reads only, and runs no code. Use `blast-radius` to prove one of its risks by running code, `teach` to understand an area in depth, and `interrogate` to try to break a diff.
- `recall` rebuilds context across recent chats. `ketchup` covers only this chat since the user's last message. Resuming one specific chat or branch is the Session pickup playbook.
- `figure-it-out` designs one rigorous run. The Autonomous run playbook drives one task to a finish condition.

The commands `loop`, `simplify`, `run`, and `orchestrate` are outside vibestack. Recommend one only when the host provides it.

## Playbooks and principles

The `playbook` skill picks a list of steps from the task description. Individual playbooks have no command of their own. These phrases select one directly.

- "babysit this pr" or "check on pr 123" runs Babysit. It drives the PR to merge-ready and stops there. It doesn't merge unless the user asks to merge, land, or ship.
- "land the stack" runs Shipping.
- "take over this branch" runs Session pickup.
- "pause safely" runs Pause safely.
- "full autopilot on this queue" runs Autopilot-full. "autopilot, don't merge" runs Autopilot-stack.
- "run the eval playbook" runs Eval.

The Playbooks section of [`playbook`](../playbook/SKILL.md) lists every playbook.

For work that spans phases or stacked PRs, asking `playbook` for a plan runs the [Multi-phase plan playbook](../playbook/playbooks/multi-phase-plan.md), which writes the plan and doesn't implement it. For a design question, the Prototype playbook or `architect` settles it in code first.

Principles are one-rule skills that `playbook` reads and cites in its replies. The user rarely invokes one. They steer with the names instead, as in "apply prove it works. show me the real output." To invoke one directly, use the full plugin skill name, such as `principle-prove-it-works`. The principles index in [`playbook`](../playbook/SKILL.md) lists them.

## Fix a run that went wrong

| Symptom | Fix |
|---|---|
| The mode stopped applying after a few turns | Context compaction can trim or drop the skill. Start each new task, or resume after compaction, with `playbook` again. |
| A question got treated as the next step of the last task | Say "new task", or say the turn doesn't need the mode. |
| A new model choice had no effect | Check the [delegation instructions](../playbook/references/delegation.md) for role overrides and the models available to this host. |
| Runs cost more than expected | See the cost paragraph under Get set up. |
| A skill didn't load on its own | In Claude Code and Codex, only `setup-vibestack`, `grill-me`, and `humanizer` allow automatic invocation. Call the skill explicitly or use a playbook that reads it. |
| Parallel agents overwrote each other | Give each writer its own worktree or run the writes one at a time. |
| An overnight run moved but finished nothing | Give each iteration a check that can pass or fail, and stop when it passes. |
| The reply claims success from a green build | Ask for the real command, flow, stored value, or profile. That's the prove-it-works principle. |

For a run that drifts, [`references/prompting.md`](references/prompting.md) has one-line steers.

## Make vibestack my own

- [`automate-me`](../automate-me/SKILL.md) drafts a personal mode skill from the user's own history, to use alongside `playbook`.
- [`reflect`](../reflect/SKILL.md) after a session turns its lessons into skill edits the user approves.
- `playbook write a skill for <workflow>` runs the authoring playbook. The eval playbook tests a skill change blind.
- Fix a misbehaving skill in its own PR, not inside the feature work where it went wrong.

## Reply

Lead with the answer. Give at most one example prompt in a code block, adapted from [`references/recipes.md`](references/recipes.md) when one fits, then the link to that file. Keep it short unless the user asked for the whole map.

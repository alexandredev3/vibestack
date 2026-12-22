# Vibestack skills

After you [install Vibestack](../README.md#install-from-a-clone), pick a task below. Each guide gives you a command and an example request. Send them together in your agent's chat.

| Agent | Example |
|---|---|
| Claude Code | `/vibestack:how Where does the CLI read my config file?` |
| Codex | `$vibestack:how Where does the CLI read my config file?` |

For other agents, use the name in your agent's skill list. See [setup](setup.md) for host requirements and local development.

## Start a task

| Task | Skill |
|---|---|
| Pick a skill and get a prompt to try | [`playbook-help`](playbook-help.md) |
| Give the agent a goal and let it choose the steps | [`playbook`](playbook.md) |
| Choose a model and reasoning level for each role | [`setup-vibestack`](setup-vibestack.md) |
| Check that the agent understood your request | [`in-your-own-words`](in-your-own-words.md) |
| Improve a prompt before sending it | [`sharpen`](sharpen.md) |

## Understand the code

| Task | Skill |
|---|---|
| Trace a code path or find where a change belongs | [`how`](how.md) |
| Look up the reasons behind a decision | [`why`](why.md) |
| Learn how a subsystem works and why it works that way | [`teach`](teach.md) |
| Hear the last reply again in plain English | [`bro`](bro.md) |

## Design and build

| Task | Skill |
|---|---|
| Work through open design questions together | [`grill-me`](grill-me.md) |
| Compare module boundaries and API designs | [`architect`](architect.md) |
| Combine the best parts of independent attempts | [`arena`](arena.md) |
| Divide work among agents or run a race | [`swarm`](swarm.md) |
| Plan and carry out a change that spans several systems | [`figure-it-out`](figure-it-out.md) |
| Fix a bug starting with a failing test | [`tdd`](tdd.md) |
| Write or review TypeScript | [`typescript-best-practices`](typescript-best-practices.md) |
| Build a page that starts a Claude Code routine | [`make-bot-ui`](make-bot-ui.md) |

## Review a change

| Task | Skill |
|---|---|
| Understand a PR or MR before reviewing it | [`pr-brief`](pr-brief.md) |
| Check what could break outside the diff | [`blast-radius`](blast-radius.md) |
| Have independent reviewers reproduce bugs | [`interrogate`](interrogate.md) |
| Remove unnecessary comments and fix issues they hide | [`no-comments`](no-comments.md) |
| Decide whether to split a change and open drafts | [`big-bang-merge`](big-bang-merge.md) |

## Verify behavior

| Task | Skill |
|---|---|
| Check whether a benchmark supports a performance claim | [`benchmark-checklist`](benchmark-checklist.md) |
| Draw a flow and find paths that break its rules | [`statechart`](statechart.md) |
| Give agents a repeatable way to exercise the app | [`create-verification-skill`](create-verification-skill.md) |
| Check the feature map against the running app | [`maintain-verification-skill`](maintain-verification-skill.md) |
| Build a reusable check for a property the code must satisfy | [`create-formal-verification-skill`](create-formal-verification-skill.md) |
| Check whether a formal model still matches the code | [`maintain-formal-verification-skill`](maintain-formal-verification-skill.md) |

## Keep track of work

| Task | Skill |
|---|---|
| Log decisions and evidence during a long task | [`show-me-your-work`](show-me-your-work.md) |
| Catch up on this chat and see what needs your input | [`ketchup`](ketchup.md) |
| Watch a subtitled recap of this chat | [`ketchup-video`](ketchup-video.md) |
| Pick up a topic across recent chats | [`recall`](recall.md) |

## Write and edit

| Task | Skill |
|---|---|
| Draft or review docs, PR descriptions, and commit messages | [`technical-writing`](technical-writing.md) |
| Edit a draft in your own voice | [`humanizer`](humanizer.md) |

## Improve future runs

| Task | Skill |
|---|---|
| Turn your working habits into a personal skill | [`automate-me`](automate-me.md) |
| Propose skill edits based on this session | [`reflect`](reflect.md) |
| Change the repo to prevent recurring mistakes | [`correct`](correct.md) |

## Engineering principles

Each principle guides one kind of decision. `playbook` applies them as needed. You can also call one directly or ask the agent to apply it mid-task.

### Design choices

| Task | Principle |
|---|---|
| Decide which features matter most to users | [`principle-experience-first`](principle-experience-first.md) |
| Compare prototypes for an unfamiliar design | [`principle-exhaust-the-design-space`](principle-exhaust-the-design-space.md) |
| Rethink a design around a new requirement | [`principle-redesign-from-first-principles`](principle-redesign-from-first-principles.md) |
| Choose data structures based on how the code uses them | [`principle-foundational-thinking`](principle-foundational-thinking.md) |
| Represent valid states in the data model | [`principle-model-the-domain`](principle-model-the-domain.md) |
| Validate input where it enters the system | [`principle-boundary-discipline`](principle-boundary-discipline.md) |
| Let the compiler reject invalid values | [`principle-type-system-discipline`](principle-type-system-discipline.md) |
| Make a command safe to retry after a crash | [`principle-make-operations-idempotent`](principle-make-operations-idempotent.md) |
| Keep concurrent writers from overwriting each other | [`principle-separate-before-serializing-shared-state`](principle-separate-before-serializing-shared-state.md) |

### Refactoring and migrations

| Task | Principle |
|---|---|
| Keep the change small | [`principle-laziness-protocol`](principle-laziness-protocol.md) |
| Remove dead code before adding a feature | [`principle-subtract-before-you-add`](principle-subtract-before-you-add.md) |
| Make a value easier to trace through the code | [`principle-minimize-reader-load`](principle-minimize-reader-load.md) |
| Move all callers off an internal API and remove it | [`principle-migrate-callers-then-delete-legacy-apis`](principle-migrate-callers-then-delete-legacy-apis.md) |
| Decide which parts can break temporarily during a rewrite | [`principle-outcome-oriented-execution`](principle-outcome-oriented-execution.md) |
| Verify each step of a migration before continuing | [`principle-sequence-verifiable-units`](principle-sequence-verifiable-units.md) |

### Debugging and testing

| Task | Principle |
|---|---|
| Test an assumption that several failed fixes share | [`principle-attack-the-premise`](principle-attack-the-premise.md) |
| Find the first point where the code went wrong | [`principle-fix-root-causes`](principle-fix-root-causes.md) |
| Test what callers can observe | [`principle-test-behavior-not-implementation`](principle-test-behavior-not-implementation.md) |
| Verify a change against the actual result | [`principle-prove-it-works`](principle-prove-it-works.md) |
| Explain what a measurement tells you | [`principle-explain-the-number`](principle-explain-the-number.md) |

### Working with agents

| Task | Principle |
|---|---|
| Build a tool to repeat or verify the work | [`principle-build-the-lever`](principle-build-the-lever.md) |
| Turn a recurring correction into an automated check | [`principle-encode-lessons-in-structure`](principle-encode-lessons-in-structure.md) |
| Keep large logs and files out of the main chat | [`principle-guard-the-context-window`](principle-guard-the-context-window.md) |
| Let the agent make reversible decisions while you're away | [`principle-never-block-on-the-human`](principle-never-block-on-the-human.md) |

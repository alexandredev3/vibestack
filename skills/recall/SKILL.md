---
name: recall
description: "Reconstruct your recent working context from your own chat history, live state, and the shared record (user reports, prior fixes, incidents), then hand back a tight current-state brief. Use for 'recall my work on X', 'catch me up', 'what have I been working on', 'where did I leave off', before starting or resuming work."
disable-model-invocation: true
---

# Recall

**Before you start or resume work, you rebuild the user's recent working context and hand back a tight capsule of where things stand now and what to do next.**

Read sibling skills at `../<name>/SKILL.md` relative to this file. For principles, prefix the folder name with `principle-`.

Keep it tight and on-topic. Read only what the in-scope threads need, then stop.

Your context lives in two records. Your own chat history holds what you did and decided. The shared record holds everything that happened around the same code under other names: the symptoms users keep reporting, the fixes that shipped and got reverted, the errors still firing in prod. That second record lives in source control, the issue tracker, chat and issue channels, long-form docs, and error tracking. A feature with a long bug tail keeps most of its story there, so don't reconstruct it from your transcripts alone.

1. Classify, then route. To resume one prior chat, use the [session pickup playbook](../playbook/playbooks/session-pickup.md). To turn habits into a durable skill, use **automate-me**. Recall loads working context across recent chats before you act. If the user already gave you a full state capsule (paths, branch, the change), use it and skip the mining.
2. Lock the scope before searching. Pin the window ("recent" is a real range, default the last 7 days), the topic if named, and the workspace (default the active one. Never read another project's transcripts without being asked). State the scope back. Never quietly turn "all" into "recent N".
3. Search prior chats using [session evidence](../playbook/references/history.md). Skip the current chat, workers, evals and tests. Order by activity time and read only the parts matching the topic. When [delegation](../playbook/references/delegation.md) is available and there are more than two chats, split identified sessions across workers. Otherwise search directly. Keep one block per chat with its ID or link, topic, goal, decisions, open threads, corrections and artifacts. Keep raw transcripts out of the brief. If history is unavailable, disclose the gap and continue with the shared record and live state.
4. Sweep the shared record whenever the topic names a feature, file, subsystem, area or bug. Ask what the current state is, what was tried and didn't hold, and what users still report. Investigate each source in parallel with the history search when possible. Distinguish empty results from inaccessible sources. Skip this step only for pure activity recall with no named target ("what did I do this week").
5. Verify against live state. Check the branches, PRs and tickets with Git and available project tools. When the answer hinges on what an agent actually did, verify the claim in the matching transcript or tool trace. Label any claim you can't verify.
6. Write the brief to the contract below. Group by thread. Stay on the named topic.

## Output contract

Lead with the capsule, then the thread status, then the problems, then the next move. Deeper detail goes below or gets cut.

- **Capsule.** At most 5 bullets. What this work is and where it stands overall.
- **Threads.** One line each, prefixed with exactly one status tag: `[merged #N]`, `[open PR #N]`, `[in flight <branch>]`, `[verified, uncommitted]`, `[reverted #N]`, or `[planned, not started]`. A thread with no tag is not done yet, so tag it.
- **Problems.** At most 5, the recurring ones. Include the symptoms users keep reporting and any fix that shipped and was reverted, so the next attempt starts where the last one failed.
- **Next move.** The single most useful next action, concrete.

An adjacent feature or ticket stays out unless it blocks this one. When the capsule and thread lines outgrow a screen, cut detail before you cut threads. Write the brief through the **humanizer** skill, cite chat findings by ID or link and shared-record findings by their source (PR #, ticket ID, chat permalink, error-tracker issue), and sanitize private context before any public output.

**Reply:** the brief, to the contract above.

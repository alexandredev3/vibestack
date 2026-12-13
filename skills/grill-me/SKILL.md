---
name: grill-me
description: Interview the user relentlessly about a plan or design, in rounds of numbered questions, until reaching shared understanding, resolving each branch of the decision tree. Only when the user explicitly asks to implement it, build the agreed plan as draft PRs/MRs, split into a stack only when it's too big for one. Use when user wants to stress-test a plan, get grilled on their design, or mentions "grill me".
---

Interview me relentlessly about every aspect of this plan until we reach a shared understanding. Map the plan as a design tree: every decision branches into the decisions that hang off it.

Work the tree in rounds. The frontier is every decision whose prerequisites are already settled: the questions you can ask now without guessing at answers you haven't heard yet. Ask the whole frontier in one round. Number each question and give your recommended answer, then wait for my answers before the next round.

Format a round like so:

```
❓ **Q1** - **<question title>**: <question body, which can run several paragraphs and list choices>

➡️ <your recommended answer>

---

❓ **Q2** - **<question title>**: <question body>

➡️ <your recommended answer>
```

Word each question so "yes" accepts your recommended answer. Make each recommendation clear, and when you can, show with an example how the solution would look. Apply the **humanizer** skill to the question bodies, recommendations, and examples.

My answers settle decisions, which pushes the frontier outward and unblocks the questions that depended on them. Recompute the frontier after each round and ask the next one. A question that depends on another question still open in this round belongs in a later round. If an answer shows that two questions in a round depended on each other after all, reopen the affected one in the next round.

If my instructions say to ask one question at a time, make each round a single question from the frontier.

Finding facts is your job, never mine. When a frontier question needs a fact you can look up in the codebase, the filesystem, or a tool, spawn a subagent with `subagent_type: "general-purpose"` and a fresh context, not a fork, to find it. Don't ask me for anything you could look up yourself. Don't wait on the lookup either: a running lookup is an unsettled prerequisite, so only the questions downstream of it wait for its report. Ask the rest of the frontier now. The decisions are mine. Put each one to me and wait, and never answer one yourself.

Other vibestack skills named here in bold live at `../<name>/SKILL.md` from this file. Read and follow that file when a step names one, since most vibestack skills load only when the user calls them.

When the plan describes something that moves between states, such as a product flow, a protocol, or a retry loop, run the **statechart** skill after we agree on the states and the rules. Put each bug path it reports in the next round as a question. Run it again once I answer them, until no rule breaks. Keep the final chart and the rules with the plan. If I later ask you to implement it, pass them to **big-bang-merge** so each bug path becomes a test.

The grilling is done when the frontier is empty: every branch of the design tree visited and nothing left silently assumed. Then list the decisions we made and ask me to confirm that we share an understanding. A confirmation is not a request to build, so stop there. If the plan needs code, end by saying I can ask you to implement it.

Run the **big-bang-merge** skill only when I explicitly ask you to implement the plan, for example "implement it" or "build it". Until then, write no code and don't start big-bang-merge. When I ask, pass it the agreed plan. Its Propose part decides between one PR and a stack, and asks me for one go-ahead. After I say go, write each PR's code in landing order while its Land part does the git work: branches, fast checks, the review, commits, and draft PRs/MRs. Commit or push nothing before the go-ahead.

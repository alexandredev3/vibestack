### Session pickup

**You own the resume point. Read the prior trail, don't redo it.**

1. Locate the prior trail using [session evidence](../references/history.md). Read the requested chat's overview and last messages first, then scan back for decision points. If the chat is unavailable, use the handoff, decision log or branch and flag missing context. For long transcripts, delegate a summary of the scoped material when possible (the **principle-guard-the-context-window** skill).
2. Reconstruct the branch, worktree, landed changes (`git log`, `git diff` against the base), open tasks and decisions. Distinguish documented decisions from what you can infer from the code.
3. Compare what shipped against what was planned. Name the resume point and reuse verified work. Revisit only the parts where evidence is missing or conflicts with live state.
4. Route the remaining work to the matching playbook and pick the verdict: continue the execution, ship a finished recommendation, ratify or override a prior conclusion, or postmortem a failed run. The pickup playbook ends here. The routed playbook owns the rest.
5. Verify the inherited claims against the original goal on the real artifact (the **principle-prove-it-works** skill). A passing prior self-report is not the proof.

**Reply:** where the prior agent stopped, what you inherited vs redid (ideally nothing redone), the resume point, and the outcome.

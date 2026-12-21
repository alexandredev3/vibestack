# Model of an MR folder

`PrBriefFixed.tla` models one MR's folder (`report.md`, `state.json`, the worktree and the lock) shared by two Claude sessions on one machine. The **statechart** skill checks it with TLC. It covers runs on this MR, the cleanup pass that runs on other MRs, reuse, "go deeper", follow-ups, Ctrl-C, sessions ending, pushes, target branch moves, merge, close, reopen and the 7-day clock.

The model assumes the owner stays identifiable between steps and that the end of a session can be detected. The scripts use a run ID across shells. If the host has no stable process ID or a sandbox hides the owner at any step, the scripts expire the lock after 7 days without a recorded step. The shell fixtures exercise the handoff, expiry, overlapping follow-ups and `--unlock` separately.

## Rules

Each rule is an invariant in the spec. All of them hold across 54,738 states with two sessions.

| Rule | Invariant |
|---|---|
| `report.md` always describes the head and base in `state.json`, and an interrupted run leaves the previous whole brief or nothing | `ReportMatchesState` |
| A reuse runs only when the platform's head and base match `state.json`, and it prints a report about them | `ReuseIsCurrent` |
| Cleanup never removes a worktree that a brief, "go deeper" or follow-up is using | `CleanupSparesBusyWorktree` |
| During analysis, the worktree stays at the head being analyzed | `WorktreeStaysAtAnalyzedHead` |
| "Since last brief" compares against the last complete brief | `DeltaAgainstLastComplete` |
| "Go deeper" never mixes two commits in one report | `DeeperNeverMixesCommits` |
| No state is stuck | `NoDeadlock` |

Rule 1 (never write to the user's checkout or the platform) holds by construction: no step in the model does either. The model leaves out artifacts, threads, memory, force-pushes, and the leftover stage folder of an interrupted save.

## Bug paths the first model found

The design before the lock and the one-rename save broke six of the seven rules:

- **A** (cleanup, rules 4 and 6, 4 steps): a brief's lanes are reading the worktree, the MR is merged, and any other brief's cleanup deletes the worktree under them.
- **B** (interrupted save, rules 2 and 5, 5 steps): a run writes `report.md` and is interrupted before `state.json`.
- **C** (reuse, rule 3, 9 steps): cleanup deletes the folder between the two writes, `state.json` lands alone, and a later reuse prints a report that isn't there.
- **D** (go deeper, 13 steps): a deeper run on the old head merges into a full brief of the new head.
- **E** (delta, 15 steps): two full runs at once, so one compares against a brief that is no longer the latest.

The fixes are the per-MR lock (`scripts/lib.sh`, `scripts/lock.sh`) and the one-rename save (`scripts/save.sh`). `scripts/test.sh` replays each path against the real scripts.

## The chart

`chart.mmd` is the lifecycle for one session, drawn from `One.tla` with `viewOne.mjs`. The two-session state space is too large to draw.

## Check it again

Use Node 22.18 to 22.x or Node 23.6 or later. The [statechart skill](../../../statechart/SKILL.md) runs TLA-ts in TLC 1.7.4 compatibility mode. The first run uses npm and may need the network. Run these commands from this folder.

```sh
statechart=../../../statechart/scripts/statechart
sh "$statechart" PrBriefFixed.tla --config PrBriefFixed.cfg --view viewFixed.mjs --out /tmp/pr-brief-model
sh "$statechart" One.tla --config One.cfg --view viewOne.mjs --out /tmp/pr-brief-chart
```

Use a new `--out` folder each time.

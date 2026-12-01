# Model of an MR folder

`PrTriageFixed.tla` models one MR's folder (`report.md`, `state.json`, the worktree and the lock) shared by two Claude sessions on one machine. The **statechart** skill checks it with TLC. It covers runs on this MR, the cleanup pass that runs on other MRs, reuse, "go deeper", follow-ups, Ctrl-C, sessions ending, pushes, target branch moves, merge, close, reopen and the 7-day clock.

## Rules

Each rule is an invariant in the spec. All of them hold across 54,738 states with two sessions.

| Rule | Invariant |
|---|---|
| `report.md` always describes the head and base in `state.json`, and an interrupted run leaves the previous whole triage or nothing | `ReportMatchesState` |
| A reuse runs only when the platform's head and base match `state.json`, and it prints a report about them | `ReuseIsCurrent` |
| Cleanup never removes a worktree that a triage, "go deeper" or follow-up is using | `CleanupSparesBusyWorktree` |
| During analysis, the worktree stays at the head being analyzed | `WorktreeStaysAtAnalyzedHead` |
| "Since last triage" compares against the last complete triage | `DeltaAgainstLastComplete` |
| "Go deeper" never mixes two commits in one report | `DeeperNeverMixesCommits` |
| No state is stuck | `NoDeadlock` |

Rule 1 (never write to the user's checkout or the platform) holds by construction: no step in the model does either. The model leaves out artifacts, threads, memory, force-pushes, and the leftover stage folder of an interrupted save.

## Bug paths the first model found

The design before the lock and the one-rename save broke six of the seven rules:

- **A** (cleanup, rules 4 and 6, 4 steps): a triage's lanes are reading the worktree, the MR is merged, and any other triage's cleanup deletes the worktree under them.
- **B** (interrupted save, rules 2 and 5, 5 steps): a run writes `report.md` and is interrupted before `state.json`.
- **C** (reuse, rule 3, 9 steps): cleanup deletes the folder between the two writes, `state.json` lands alone, and a later reuse prints a report that isn't there.
- **D** (go deeper, 13 steps): a deeper run on the old head merges into a full triage of the new head.
- **E** (delta, 15 steps): two full runs at once, so one compares against a triage that is no longer the latest.

The fixes are the per-MR lock (`scripts/lib.sh`, `scripts/lock.sh`) and the one-rename save (`scripts/save.sh`). `scripts/test.sh` replays each path against the real scripts.

## The chart

`chart.mmd` is the lifecycle for one session, drawn from `One.tla` with `viewOne.mjs`. The two-session state space is too large to draw.

## Check it again

TLC needs Java and `tla2tools.jar` v1.7.4. The statechart skill installs both with `mise`, or reads `TLA2TOOLS` and `JAVA`:

```sh
statechart=../../../statechart/scripts/statechart
sh "$statechart" PrTriageFixed.tla --config PrTriageFixed.cfg --view viewFixed.mjs --out /tmp/pr-triage-model
sh "$statechart" One.tla --config One.cfg --view viewOne.mjs --out /tmp/pr-triage-chart
```

Use a new `--out` folder each time.

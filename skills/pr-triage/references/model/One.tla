---- MODULE One ----
\* PrTriage plus the two agreed fixes:
\*   Q31  a per-MR lock held by triage, go deeper and follow-ups; a second
\*        session stops; cleanup skips a locked folder; a lock whose Claude
\*        process has ended counts as free.
\*   Q32  report.md, report.html and state.json are swapped in by one rename.
EXTENDS Naturals

CONSTANTS Sessions, MaxHead, MaxBase

VARIABLES
    head, base, mr, idle7,
    folder, savedHead, savedBase, reportHead, reportBase, wt, lock,
    pc, kind, target, tbase, deltaBase,
    lastComplete, badReuse, yanked, staleDelta, mixed

platform == <<head, base, mr, idle7>>
disk == <<folder, savedHead, savedBase, reportHead, reportBase, wt>>
sess == <<pc, kind, target, tbase, deltaBase>>
hist == <<lastComplete, badReuse, yanked, staleDelta, mixed>>
vars == <<platform, disk, lock, sess, hist>>

Free == "free"
Rest == {"idle", "done", "reused", "refused"}
Busy == {"preparing", "analyzing", "deeper", "saving", "followup"}
UsesWorktree == {"analyzing", "deeper", "followup"}

CanLock(s) == lock \in {Free, s}
NeedsCleanup == folder /\ lock = Free /\ (mr # "open" \/ idle7)
SomeoneOnWorktree == \E t \in Sessions : pc[t] \in UsesWorktree
Wipe == /\ folder' = FALSE /\ savedHead' = 0 /\ savedBase' = 0
        /\ reportHead' = 0 /\ reportBase' = 0 /\ wt' = 0

Init ==
    /\ head = 1 /\ base = 1 /\ mr = "open" /\ idle7 = FALSE
    /\ folder = FALSE /\ savedHead = 0 /\ savedBase = 0
    /\ reportHead = 0 /\ reportBase = 0 /\ wt = 0 /\ lock = Free
    /\ pc = [s \in Sessions |-> "idle"]
    /\ kind = [s \in Sessions |-> "full"]
    /\ target = [s \in Sessions |-> 0]
    /\ tbase = [s \in Sessions |-> 0]
    /\ deltaBase = [s \in Sessions |-> 0]
    /\ lastComplete = 0 /\ badReuse = FALSE /\ yanked = FALSE
    /\ staleDelta = FALSE /\ mixed = FALSE

YouRunTriage(s) ==
    /\ pc[s] \in Rest
    /\ CanLock(s)
    /\ idle7' = FALSE
    /\ LET clean == FALSE   \* a run never cleans its own MR's folder
           f == folder /\ ~clean
           sh == IF clean THEN 0 ELSE savedHead
           sb == IF clean THEN 0 ELSE savedBase
       IN
       /\ IF clean THEN Wipe ELSE UNCHANGED disk
       /\ yanked' = (yanked \/ (clean /\ wt # 0 /\ SomeoneOnWorktree))
       /\ target' = [target EXCEPT ![s] = head]
       /\ tbase' = [tbase EXCEPT ![s] = base]
       /\ kind' = [kind EXCEPT ![s] = "full"]
       /\ \/ /\ f /\ sh = head /\ sb = base
             /\ pc' = [pc EXCEPT ![s] = "reused"]
             /\ lock' = Free
             /\ badReuse' = (badReuse \/ reportHead # head \/ reportBase # base)
             /\ UNCHANGED deltaBase
          \/ /\ pc' = [pc EXCEPT ![s] = "preparing"]
             /\ lock' = s
             /\ deltaBase' = [deltaBase EXCEPT ![s] =
                    IF f /\ sh # 0 /\ sh # head THEN sh ELSE 0]
             /\ UNCHANGED badReuse
    /\ UNCHANGED <<head, base, mr, lastComplete, staleDelta, mixed>>

YouRunTriageOnAnotherMR(s) ==
    /\ pc[s] \in Rest
    /\ NeedsCleanup
    /\ Wipe
    /\ yanked' = (yanked \/ (wt # 0 /\ SomeoneOnWorktree))
    /\ UNCHANGED <<platform, lock, sess, lastComplete, badReuse, staleDelta, mixed>>

WorktreeMovesToHead(s) ==
    /\ pc[s] = "preparing"
    /\ wt' = target[s] /\ folder' = TRUE
    /\ pc' = [pc EXCEPT ![s] = "analyzing"]
    /\ UNCHANGED <<platform, savedHead, savedBase, reportHead, reportBase, lock,
                   kind, target, tbase, deltaBase, hist>>

LanesFinish(s) ==
    /\ pc[s] \in {"analyzing", "deeper"}
    /\ pc' = [pc EXCEPT ![s] = "saving"]
    /\ UNCHANGED <<platform, disk, lock, kind, target, tbase, deltaBase, hist>>

\* Q32: one rename swaps in report.md, report.html and state.json together.
TriageIsSaved(s) ==
    /\ pc[s] = "saving"
    /\ folder' = TRUE
    /\ reportHead' = target[s] /\ reportBase' = tbase[s]
    /\ savedHead' = target[s] /\ savedBase' = tbase[s]
    /\ staleDelta' = (staleDelta \/
          (kind[s] = "full" /\ deltaBase[s] # 0 /\ deltaBase[s] # lastComplete))
    /\ mixed' = (mixed \/
          (kind[s] = "deeper" /\ reportHead # 0 /\ reportHead # target[s]))
    /\ lastComplete' = target[s]
    /\ lock' = Free
    /\ pc' = [pc EXCEPT ![s] = "done"]
    /\ UNCHANGED <<platform, wt, kind, target, tbase, deltaBase, badReuse, yanked>>

YouGoDeeper(s) ==
    /\ pc[s] \in Rest
    /\ CanLock(s)
    /\ folder /\ savedHead # 0
    /\ idle7' = FALSE
    /\ IF head = savedHead
       THEN /\ pc' = [pc EXCEPT ![s] = "deeper"]
            /\ lock' = s
            /\ kind' = [kind EXCEPT ![s] = "deeper"]
            /\ target' = [target EXCEPT ![s] = savedHead]
            /\ tbase' = [tbase EXCEPT ![s] = savedBase]
            /\ deltaBase' = [deltaBase EXCEPT ![s] = 0]
       ELSE /\ pc' = [pc EXCEPT ![s] = "refused"]
            /\ UNCHANGED <<lock, kind, target, tbase, deltaBase>>
    /\ UNCHANGED <<head, base, mr, disk, hist>>

YouStartAFollowUp(s) ==
    /\ pc[s] \in {"done", "reused"}
    /\ CanLock(s)
    /\ wt # 0
    /\ lock' = s
    /\ pc' = [pc EXCEPT ![s] = "followup"]
    /\ UNCHANGED <<platform, disk, kind, target, tbase, deltaBase, hist>>

FollowUpEnds(s) ==
    /\ pc[s] = "followup"
    /\ lock' = Free
    /\ pc' = [pc EXCEPT ![s] = "done"]
    /\ UNCHANGED <<platform, disk, kind, target, tbase, deltaBase, hist>>

\* Ctrl-C: the Claude process lives on, so its lock stays until it reruns or exits.
RunIsInterrupted(s) ==
    /\ pc[s] \in Busy
    /\ pc' = [pc EXCEPT ![s] = "idle"]
    /\ UNCHANGED <<platform, disk, lock, kind, target, tbase, deltaBase, hist>>

\* The Claude process exits or dies; its lock now counts as free.
SessionEnds(s) ==
    /\ pc[s] # "idle" \/ lock = s
    /\ pc' = [pc EXCEPT ![s] = "idle"]
    /\ lock' = IF lock = s THEN Free ELSE lock
    /\ UNCHANGED <<platform, disk, kind, target, tbase, deltaBase, hist>>

AuthorPushes ==
    /\ mr = "open" /\ head < MaxHead
    /\ head' = head + 1
    /\ UNCHANGED <<base, mr, idle7, disk, lock, sess, hist>>

TargetBranchMoves ==
    /\ mr = "open" /\ base < MaxBase
    /\ base' = base + 1
    /\ UNCHANGED <<head, mr, idle7, disk, lock, sess, hist>>

MRIsMerged ==
    /\ mr = "open" /\ mr' = "merged"
    /\ UNCHANGED <<head, base, idle7, disk, lock, sess, hist>>

MRIsClosed ==
    /\ mr = "open" /\ mr' = "closed"
    /\ UNCHANGED <<head, base, idle7, disk, lock, sess, hist>>

MRIsReopened ==
    /\ mr = "closed" /\ mr' = "open"
    /\ UNCHANGED <<head, base, idle7, disk, lock, sess, hist>>

SevenDaysPass ==
    /\ folder /\ ~idle7
    /\ \A t \in Sessions : pc[t] \in Rest
    /\ idle7' = TRUE
    /\ UNCHANGED <<head, base, mr, disk, lock, sess, hist>>

Next ==
    \/ \E s \in Sessions : YouRunTriage(s)
    \/ \E s \in Sessions : YouRunTriageOnAnotherMR(s)
    \/ \E s \in Sessions : WorktreeMovesToHead(s)
    \/ \E s \in Sessions : LanesFinish(s)
    \/ \E s \in Sessions : TriageIsSaved(s)
    \/ \E s \in Sessions : YouGoDeeper(s)
    \/ \E s \in Sessions : YouStartAFollowUp(s)
    \/ \E s \in Sessions : FollowUpEnds(s)
    \/ \E s \in Sessions : RunIsInterrupted(s)
    \/ \E s \in Sessions : SessionEnds(s)
    \/ AuthorPushes \/ TargetBranchMoves
    \/ MRIsMerged \/ MRIsClosed \/ MRIsReopened \/ SevenDaysPass

Spec == Init /\ [][Next]_vars

ReportMatchesState == reportHead = savedHead /\ reportBase = savedBase
ReuseIsCurrent == ~badReuse
CleanupSparesBusyWorktree == ~yanked
WorktreeStaysAtAnalyzedHead ==
    \A t \in Sessions : pc[t] \in {"analyzing", "deeper"} => wt = target[t]
DeltaAgainstLastComplete == ~staleDelta
DeeperNeverMixesCommits == ~mixed
ChartView == <<head, base, mr, idle7, folder, savedHead, savedBase, wt, lock, pc>>
====

const sessionLabel = {
  idle: "Idle",
  done: "Triage done",
  reused: "Reused the saved report",
  refused: "Refused, MR moved on",
  preparing: "Fetching the MR head",
  analyzing: "Lanes analyzing",
  deeper: "Going deeper",
  saving: "Saving the triage",
  followup: "Follow-up running",
};

const folderLabel = (v) => {
  if (!v.folder) return "No folder";
  if (v.reportHead !== v.savedHead || v.reportBase !== v.savedBase)
    return "report.md and state.json disagree";
  if (v.savedHead === 0) return "Worktree only";
  if (v.wt === 0) return "Saved triage, worktree gone";
  if (v.savedHead === v.head && v.savedBase === v.base) return "Saved triage, current";
  return "Saved triage, MR moved on";
};

const lockLabel = (l) => (l === "free" ? "Free" : `Held by session ${l}`);

export const state = (v) => ({
  "MR folder": folderLabel(v),
  Lock: lockLabel(v.lock),
  "Session A": sessionLabel[v.pc.A],
  "Session B": sessionLabel[v.pc.B],
});

const steps = {
  YouRunTriage: "you run triage on this MR",
  YouRunTriageOnAnotherMR: "you run triage on another MR (its cleanup runs)",
  WorktreeMovesToHead: "the worktree moves to the MR head",
  LanesFinish: "the lanes finish",
  TriageIsSaved: "the triage is saved",
  YouGoDeeper: "you ask to go deeper",
  YouStartAFollowUp: "you start blast-radius or teach",
  FollowUpEnds: "the follow-up ends",
  RunIsInterrupted: "you press Ctrl-C",
  SessionEnds: "the Claude session ends",
  AuthorPushes: "the author pushes",
  TargetBranchMoves: "the target branch moves",
  MRIsMerged: "the MR is merged",
  MRIsClosed: "the MR is closed",
  MRIsReopened: "the MR is reopened",
  SevenDaysPass: "7 days pass untouched",
};
export const step = (action) => steps[action] ?? action;
export const title = "pr-triage: one MR's folder, two sessions, with lock";

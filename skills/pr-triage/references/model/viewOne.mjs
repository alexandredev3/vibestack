export const state = (v) => {
  const p = v.pc.A;
  if (p === "preparing" || p === "analyzing" || p === "saving") return "Triage running, lock held";
  if (p === "deeper") return "Going deeper, lock held";
  if (p === "followup") return "Follow-up running, lock held";
  if (v.lock === "A") return "Stopped with Ctrl-C, lock still held";
  if (!v.folder || v.savedHead === 0) return "No saved triage";
  return v.savedHead === v.head ? "Saved triage, current" : "Saved triage, MR moved on";
};
export const group = (v) => (["preparing", "analyzing", "saving", "deeper", "followup"].includes(v.pc.A) || v.lock === "A" ? "locked" : "free");
export const colors = { locked: "orange", free: "blue" };
const steps = {
  YouRunTriage: "you run triage",
  YouRunTriageOnAnotherMR: "a cleanup removes the folder [MR merged, closed or idle 7 days]",
  WorktreeMovesToHead: null, LanesFinish: null,
  TriageIsSaved: "the triage is saved",
  YouGoDeeper: "you ask to go deeper",
  YouStartAFollowUp: "you start blast-radius or teach",
  FollowUpEnds: "the follow-up ends",
  RunIsInterrupted: "you press Ctrl-C",
  SessionEnds: "the session ends",
  AuthorPushes: "the author pushes",
  TargetBranchMoves: "the author pushes",
  MRIsMerged: null, MRIsClosed: null, MRIsReopened: null, SevenDaysPass: null,
};
export const step = (action) => (action in steps ? steps[action] : action);
export const title = "pr-triage: one MR, one session";

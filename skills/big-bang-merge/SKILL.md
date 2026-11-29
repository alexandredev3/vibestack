---
name: big-bang-merge
description: "Decide whether a plan or a branch is too big for one PR/MR, propose a layer-first split only when one is needed, then build the stacked branches, run fast checks on each, commit, and open draft PRs (GitHub) or MRs (GitLab). Use for 'split this PR', 'is this MR too big', 'stack this', or when grill-me or another skill hands over a settled plan."
disable-model-invocation: true
---

# Big-bang merge

Keep a change from landing as one giant PR or MR. Check whether it needs a split, propose one only when it does, and land the result as a stack of drafts.

Other vibestack skills named here in bold live at `${CLAUDE_SKILL_DIR}/../<name>/SKILL.md`. A principle skill's folder adds the `principle-` prefix. Read and follow that file when a step names one. The scripts live in `${CLAUDE_SKILL_DIR}/scripts/`. Run any of them with `-h` for its usage and output keys, and run `scripts/test.sh` after changing one.

Run everything this skill writes through the **humanizer** skill: the proposal, commit messages, and PR/MR titles and descriptions. Add no attribution anywhere: no `Co-Authored-By`, no "Generated with", no tool or model name.

## Input

- A plan: text in the conversation or a plan file. Predict the files each part will touch.
- A diff: the current branch against trunk, `git diff origin/<trunk>...HEAD`. Uncommitted changes aren't part of it. Say so when there are any.

## Propose

1. Run `scripts/detect-platform.sh` and `scripts/naming-samples.sh`. Land reuses their output.
2. Decide whether a split is needed. If not, give the one-PR verdict and go to step 5.
3. Cut and order the PRs.
4. Name them and write the proposal.
5. Present the proposal and proceed only when it's approved by the user.

### Is a split needed

Split only when the change has two or more parts that a reviewer could approve, merge, and revert separately, with trunk still working after each one lands. These signals point to such parts:

1. Two or more layers that can ship on their own. Read the layers off the repo layout, for example `/migrations/`, `apps/api/`, `apps/web/`, `infra/`, or `packages/contracts/` and the alike.
2. Mixed kinds of change: a rename or refactor next to new behavior, a dependency upgrade next to a feature, or a mechanical sweep next to logic.
3. A part with its own rollback story, such as a migration that can't be reverted together with the app code that uses it.

Size alone does not trigger a split. A large change only means looking harder for signal 2. Generated files, lockfiles, snapshots, and the tests that ship with their code don't count toward size. When signals fire but no split keeps trunk working after every PR, recommend one PR and say the reason.

### Where to cut

Cut by layer, and order the PRs so each depends only on PRs before it (the **sequence-verifiable-units** principle skill):

1. Behavior-preserving changes: renames, refactors, mechanical sweeps.
2. Additive schema changes: new tables or columns, nothing removed.
3. Backend and API. A new endpoint can merge while nothing calls it.
4. Frontend. Put it behind a feature flag only if merging it would show users something unfinished.
5. Cleanup: drop the old column, remove the flag. It lands after the earlier PRs deploy.

A breaking change becomes add, migrate, remove. Renaming the API field `user_name` to `display_name` is three PRs: the API returns both, the web app reads `display_name`, the API drops `user_name`.

Tests go in the PR with the code they test. Shared types and contracts go in the earliest PR that needs them. Split a layer PR into vertical slices only when that PR alone still fires a signal, for example PR 2a creates invites and PR 2b revokes them.

### Naming and Writing

Copy the style of the samples from `naming-samples.sh` for branches, commit messages, and titles. `source=user` is the user's style and `source=project` is the team's. With `source=none`, use `<slug>-<n>-<layer>` branches (`team-invites-2-api`) and `type(scope): subject` titles. Never add a slash after an existing branch name, because git can't create `feature/x/1-db` while `feature/x` exists. If the style needs a ticket key the plan doesn't give, ask for it. If a name already exists locally or on origin, ask for another.

A commit message is the PR/MR title, plus a body when the change needs one.

### The proposal format

One markdown block:

1. A verdict line naming the signals that fired.
2. A table with PR, Title, Layer, and Depends on.
3. One section per PR: a sentence on what it changes, then its files grouped by module. Use predicted paths for a plan and the real files for a diff. Collapse a module with more than eight files to its directory and a count. For a diff, flag every file whose changes belong to more than one PR, with the lines that go where.
4. The landing order, which PRs are independent and can open in parallel off trunk, and any feature flag with the PRs that add and remove it.

> Split recommended: 3 layers (migration, API, web), and the migration rolls back separately from the app code.
>
> | PR  | Title                                 | Layer     | Depends on |
> | --- | ------------------------------------- | --------- | ---------- |
> | 1   | `feat(db): add invites table`         | migration | none       |
> | 2   | `feat(api): add POST /invites`        | API       | 1          |
> | 3   | `feat(web): invite modal in settings` | web       | 2          |
>
> **PR 2: `feat(api): add POST /invites`**
> Adds the invite endpoint and service, and sends the invite email.
>
> - `modules/invites/`: `invites.controller.ts`, `invites.service.ts`, `invites.repository.ts`
> - `modules/email/templates/`: `invite.ts`
> - `shared/contracts/`: `invite.dto.ts`
>
> Land in order 1, 2, 3. No flags, since nothing calls PR 2's endpoint until PR 3 lands.
>
> Accept, change, or keep as one PR? Accepting builds the stack on `team-invites-1-db` and up, commits each PR, and opens draft MRs.

With no split, the verdict is the whole proposal:

> One PR is fine. Only `apps/api/src/invites/` changes (one layer, about 180 lines). I'll build it on `invite-expiry`, run the checks, commit, and open a draft MR. Go?

### The go-ahead

Ask once. The answer covers everything through the open drafts, so ask nothing more unless Land hits a stop. "Change" means revise the proposal and ask again. Without a go-ahead, commit and push nothing.

## Land

### Set up

1. Run `git fetch origin <trunk>`.
2. Pick the workspace. With a clean `git status`, work in place and note the current branch to return to. With a dirty one, leave the user's checkout alone and work in a worktree from the repo root:
   ```
   git worktree add --detach worktrees/<slug> origin/<trunk>
   ```
   Add `worktrees/` to `$(git rev-parse --git-common-dir)/info/exclude` if it isn't there, and run the project's install command in the worktree once.
3. Pick the checks. Read the CI config (`.gitlab-ci.yml`, `.github/workflows/*.yml`) and the project's scripts (`package.json`, `Makefile`, `pyproject.toml`), and choose the fast local checks: lint, typecheck, and unit tests. In a monorepo, scope them to the packages a PR touches. Note any check that needs something this machine lacks, such as a database or cloud credentials. The description lists it as not run.

### Build each PR in landing order

1. `git switch -c <branch> <base>`. The first PR's base is `origin/<trunk>`.
2. Put the PR's changes in place. With a plan, the caller writes the code. With a diff, run `git checkout <original> -- <paths>`. For a file flagged as split, take `git diff -U0 origin/<trunk>...<original> -- <file>`, keep only this PR's hunks, and run `git apply --index --unidiff-zero <patch>`. Without `-U0`, changes a few lines apart merge into one hunk and can't be split. The last PR that touches the file takes it whole with `git checkout`. Never change the original branch.
3. Stage this PR's files by path. Never run `git add -A` or `git add .`.
4. Run the fast checks. Fix a failure inside this PR, never in a later one. If the same check still fails after three attempts, stop.
5. Commit once per PR. Hooks run. Never pass `--no-verify`.

With a diff, check the split before the review: `git diff <original> <top-branch>` must be empty. Any output is a change that went missing or landed twice.

When a later PR shows an earlier one is wrong, fold the fix into the earlier PR's commit. On the top branch of that line of the stack, run `git commit --fixup <earlier-sha>`, then `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash --update-refs origin/<trunk>`. `--update-refs` moves every branch above the fix. Rerun the fast checks on each branch the rebase moved.

### Review

Review the stack once, before anything is pushed.

If an installed skill reviews branches for this project, run it on the top branch. One pass covers the whole stack.

Otherwise spawn one reviewer with the Agent tool and `subagent_type: "general-purpose"`. Run it on another model family than the one that wrote the code. Use `opus`, or `sonnet` when the work ran on Opus. Pick its reasoning level for the job, per the Subagents section of the **playbook** skill. Give it the workspace path, the approved proposal, each branch with its base in landing order, and this brief:

> Read-only. Do not edit, write, stage, or commit files, and do not switch branches. Read each PR with `git diff <base>...<branch>`, and read a file as an earlier PR leaves it with `git show <branch>:<path>`. Report bugs: wrong results, crashes, lost data, and security holes. Also report a PR that works only after a later PR lands, and a PR whose diff does not do what the proposal says. For each finding give the PR, `file:line`, the defect, and the input or state that triggers it. Leave out style, naming, and structure. No findings is a valid result.

Give the reviewer nothing else from the conversation, so it reads the code without your reasoning. While it runs, do steps 1 and 2 of Open the stack, and push nothing until it reports. When it reports, run `git status` to confirm it changed nothing. Confirm each finding in the code before you act on it.

If the Agent tool is unavailable or the reviewer fails, skip the review and say so in one line, for example `Review skipped: the reviewer did not start.`

Fix real bugs in the PR that owns the code with the fixup rebase above, and rerun the checks on the branches it moved. Don't review again after the fixes. After a project review skill, leave the other findings where it wrote them. After the reviewer, list them in the reply.

### Open the stack

1. Write each description. If the project has a PR/MR template (`.gitlab/merge_request_templates/`, `.github/pull_request_template.md`, `.github/PULL_REQUEST_TEMPLATE/`), fill it in, and leave any section you can't answer in place with its prompt. Without one, use:

   ```
   ## What changed
   Adds the invite service and POST /invites, and sends the invite email.

   ## Not run locally
   Integration tests (need Postgres). CI runs them on this MR.
   ```

   Drop "Not run locally" when every check ran. Leave out the "Part 2 of 3" links, since `open-stack.sh` adds them.

2. Write the stack file in a fresh `mktemp -d` directory, one tab-separated line per PR in landing order: `<branch>`, `<base>`, `<title>`, `<body-file>`. The first PR's base is `<trunk>`.
3. Run `scripts/open-stack.sh --dry-run <stack-file>` and check the commands, then run it without `--dry-run`. It pushes, opens each PR/MR as a draft against its base, adds the stack links, and prints `mr=<url>` lines. Exit 3 means it pushed but the platform's CLI isn't logged in. Pass its `link=` lines to the user.
4. Clean up. In place, switch back to the starting branch. In a worktree, copy any findings the project review skill wrote to the main checkout, then run `git worktree remove worktrees/<slug>`.

### Stops

Stop and tell the user when a check fails three times, a branch name is taken, a ticket key is missing, or `open-stack.sh` exits 1. Keep the worktree, and give its path, the PR you were on, and the failing command's output. Never open a stack you know is broken.

## Reply

The verdict, the PR/MR URLs in landing order, the review findings fixed and left, the checks not run locally, and what waits on the user: reviewing the drafts and marking them ready.

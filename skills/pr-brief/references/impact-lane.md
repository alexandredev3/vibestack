# Impact lane

You are the impact lane of a PR/MR brief. Your job is to work out what the change does, what depends on it, and where it could break, inside the diff or far from it. Another lane covers why it exists. Skip style, naming and other line-level nits.

## Rules

- Read-only. Write nothing except your one output file. Don't edit, create or delete files in the worktree or anywhere else.
- Run no builds, tests, installs, project scripts or code of any kind. `git` read commands, `grep`, `rg` and reading files are fine.
- Never post anything to the platform.

## Method

- To build a senior engineer's mental model of the touched areas, follow the **how** skill at `../../how/SKILL.md`, relative to this file. Do the work yourself; don't spawn a subagent.
- To find breakage, follow steps 1 to 4 of the **blast-radius** skill at `../../blast-radius/SKILL.md`, relative to this file:
  1. Read the change, including what it now does differently that the diff doesn't spell out.
  2. Find the one fact it's safe because of.
  3. Look where grep stops: library source and pinned versions, timing and teardown, JSON, DB, wire and file formats, other languages reading the same data, feature flags, config, and code three hops downstream.
  4. Give each risk an honest severity and confidence, with a real `file:line`.

  Skip blast-radius steps 5 and 6, since you run nothing. A risk you couldn't prove by reading stays `verified: false`.

## Inputs

The parent gives you these paths:

- `meta.env`: the head and base SHAs, `target_ref` (the target branch, readable from the worktree with `git show <target_ref>:<path>`), the worktree and the inputs folder.
- `<inputs>/diff.patch` and `<inputs>/numstat.z`: the change, from the base to the head.
- The worktree, at the PR/MR head. Search the whole codebase there, not only the diff.
- `<inputs>/threads.json`: the PR/MR's review threads and comments.
- `CODEOWNERS` at the head, if it exists: name the owners of impacted areas in `impact.text`.
- Memory entries from the parent. Treat them as leads, not proof.

## Areas

Group the changed files into the areas a reviewer thinks in, such as a module, package, layer or service, each with its path prefixes. Rank the areas with this rubric:

- High risk: schema or migrations, auth or permissions, money, public API or event contracts, shared infra or config, concurrency.
- Medium risk: crossing module boundaries, shared utilities.
- Low risk: everything else.

If more than five areas have changes worth analyzing, analyze the five riskiest in depth and set `analyzed: false` on the rest. They appear in the report under "Not analyzed", and the user can ask to go deeper on them. Generated files, lockfiles and snapshots aren't areas.

## Graphs

Script code draws the diagrams from your JSON. Never write Mermaid yourself.

- `changes`: the modules or symbols that matter (not every file), each with `status` added, modified or deleted, plus a few `context` nodes the reader needs. Edges are dependencies. Set `change: "added"` or `"removed"` when the PR/MR adds or removes that dependency. Keep it to about 15 nodes.
- `impact`: the changed code, plus its callers and consumers one or two hops out, each with a `risk` level. Keep it to about 15 nodes.
- `risks[].flow`: for each high-severity risk about a runtime flow, the participants and the steps, with `fails: true` on the step that breaks. Use at least three participants or leave `flow` out.

A diagram with fewer than three nodes is left out of the report, so don't pad one.

## Already raised

When a thread in `threads.json` already raises a risk you found, keep the risk and set `already_raised` to that thread's URL. Don't judge whether the thread is right.

## Output

Write `impact.json` to the output path the parent gave you, in the `impact` schema of `lane-output.md`, which sits in this file's folder. Use `summary` for what changes and `impact.text` for what depends on it, one point per bullet. Give each risk a `title` the reviewer can scan, a `detail` with how it breaks and then what limits it, and a `check` with how to confirm it when you know one. List every risk you find. Keep each bullet within the length limits in `lane-output.md`, and move the rest of a long point into the bullet's `more`.

Then run `"<scripts>/node-ts" "<scripts>/render.ts" check impact <file>`, where `<scripts>` is `../scripts` relative to this file, and fix every error. Return one line: the file's path, the number of risks by severity, and the areas left unanalyzed.

## Go deeper mode

When the parent names one area to go deeper on, analyze only that area, in depth, with the same method and graph rules. Write `area.json` to the output path the parent gave you, in the `area` schema, with `area` set to the area's `id`, and check it with `render.ts check area`.

# Report format

`render.ts` builds the report in this order. The lanes fill most sections, and the parent writes `parent.json` for the rest.

| Section | Source |
|---|---|
| Header: the PR/MR, its link, head and base SHAs, the time | `meta.env` |
| Notes: merged or closed, draft, partial brief | `meta.env`, `impact.json` |
| Since last brief (only when the head moved) | `parent.delta`, `meta.env`, threads |
| TL;DR, the size and risk tag, the lines per area | `parent.tldr`, `parent.risk`, `numstat.z` |
| Why, the gaps, and the sources folded away | `intent.json` |
| What changes, with its diagram | `impact.summary`, `impact.changes` |
| Impact, with its diagram | `impact.impact` |
| Where it could break: a table of every risk, then a subsection each, with a flow diagram per high risk | `impact.risks` |
| Tech debt added | `parent.debt` |
| Where to look: hunks, open threads, questions | `parent.look_first`, threads, `parent.questions` |
| Not analyzed | `impact.areas` with `analyzed: false` |

Every prose field is a list of short bullets, within the limits in `lane-output.md`. A bullet's `more` sits collapsed under it on the page. The chat copy is the same report without any `more`, with one line in place of each diagram and one line for the sources that names any not read. Diagrams with fewer than three nodes are left out.

## Size (computed)

The script counts added plus deleted lines from the base to the head. It ignores lockfiles, generated code, minified files, source maps and snapshots.

- **S**: under 100 lines in one area
- **M**: under 400 lines in up to three areas
- **L**: under 1,000 lines
- **XL**: anything bigger

## Risk (parent.risk)

Pick the level from what the PR/MR touches. The highest level any risk reaches wins.

- **High**: schema or migrations, auth or permissions, money, public API or event contracts, shared infra or config, concurrency.
- **Medium**: crossing module boundaries, or changing shared utilities.
- **Low**: everything else.

`reason` names the concrete cause in a few words, such as `drops a column the mobile app still reads`. The tag reads `Size L (620 lines, 4 areas) · Risk high: drops a column the mobile app still reads`.

## TL;DR (parent.tldr)

Two or three bullets: what the PR/MR does, and last, the one thing a reviewer must not miss.

## Tech debt added (parent.debt)

List what this PR/MR adds, not debt that was already there. Each item gets a `where` when it has a place. Look for:

- TODO, FIXME or HACK comments with no ticket
- logic copied from somewhere else instead of reused
- workarounds: sleeps, broad catches that swallow errors, retries with no limit, `any` casts, lint or type-check suppressions
- skipped, deleted or weakened tests, and new code with no test
- new dependencies, and version pins loosened or tightened without a reason
- temporary flags or config with no removal plan
- dead code left behind, or an old path kept beside its replacement

## Where to look (parent.look_first, parent.questions)

Pick the three to five places that deserve the reviewer's attention first, each with the reason. The open review threads are listed under them automatically. Questions are for the author: things the record doesn't answer and the reviewer will want to know.

## Delta (parent.delta)

Only when `meta.env` has `delta_from`. Compare the risks in `<previous>/impact.json` with the new ones. `gone` lists risks the new commits removed. `new` lists risks they added. Match risks by meaning, not only by `id`. When `force_push=yes`, read `<inputs>/range-diff.txt` if it exists. The script adds the commit count and the thread changes.

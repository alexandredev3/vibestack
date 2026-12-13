# Lane output schemas

The lanes and the parent write JSON, and `scripts/render.ts` turns it into the report and its diagrams. `render.ts check <kind> <file>` names every field that doesn't match, including fields over the length limits below. A complete worked example of each file is in `scripts/test/fixtures/lanes/`.

## Length limits

The report is a briefing that a reviewer skims, so each prose field is a list of short bullets, one point per bullet. `check` fails a field over these limits:

- A bullet, and any other sentence field, has at most 35 words.
- A risk's `title` has at most 14 words. A source's `note` and `risk.reason` have at most 15.
- `tldr` has at most 3 bullets and `look_first` at most 5 places. Every other list takes as many items as you find.

When a point needs more than 35 words, write its bullet as an object. `point` is the summary the reviewer scans, and `more` holds the rest as bullets of up to 35 words each. The page shows `more` collapsed under the point, and the chat copy leaves it out:

```json
{ "point": "Every shipping callback gets a 401.", "more": ["The provider retries a 401 three times, then drops the event."] }
```

Report every gap, risk and question you find. Don't drop one to keep a list short, and don't spread one point over two bullets.

Shared types:

```ts
type Level = "high" | "medium" | "low";
type Bullet = string | { point: string; more: string[] };  // see Length limits

type Node = {
  id: string;        // unique within its graph; never shown
  label: string;     // shown; any text, the script escapes it
  status?: "added" | "modified" | "deleted" | "context"; // required in `changes`
  risk?: Level | "none";                                   // required in `impact`
  area?: string;     // an area id
};
type Edge = {
  from: string;      // a node id in the same graph
  to: string;
  change?: "added" | "removed" | "kept";  // does the PR/MR add or remove this dependency
  label?: string;
};
type Graph = { nodes: Node[]; edges: Edge[] };

type Risk = {
  id: string;            // unique, stable across runs, such as "shipping-secret"
  title: string;         // one line
  detail: Bullet[];      // how it breaks, then what limits it
  check?: string;        // how the reviewer can confirm it, such as a request to send
  where: string;         // file:line
  severity: Level;       // how bad if it happens
  confidence: Level;     // how sure you are that it happens
  verified: boolean;     // proven by reading to the point it can't be otherwise
  area?: string;
  already_raised?: string; // URL of the thread that raised it
  flow?: {               // for a high-severity risk about a runtime flow
    participants: { id: string; label: string }[];  // at least 3 to be drawn
    steps: { from: string; to: string; text: string; fails?: boolean }[];
  };
};
```

## intent (the intent lane)

```ts
type Intent = {
  why: Bullet[];               // the problem, then the chosen fix
  gaps?: Bullet[];             // where the diff departs from the intent, one gap each
  sources?: { label: string; url?: string; read: boolean; note?: string }[];
};
```

## impact (the impact lane)

```ts
type Impact = {
  summary: Bullet[];           // "What changes": one change per bullet
  areas: { id: string; label: string; paths: string[]; analyzed: boolean }[];
  changes: Graph;              // "What changes" diagram
  impact: Graph & { text: Bullet[] };  // "Impact": one bullet per consumer or path, and the diagram
  risks: Risk[];               // "Where it could break"
};
```

`areas[].paths` are path prefixes from the repo root, such as `src/billing/`. The script uses them to count lines per area for the size tag and the size table. A file outside every area counts under its top two folders.

## parent (written by the parent)

```ts
type Parent = {
  tldr: Bullet[];                       // 2 or 3 bullets; the last is the one thing not to miss
  risk: { level: Level; reason: string };  // the rubric in report-format.md
  debt: { text: string; where?: string }[];
  look_first: { where: string; why: string }[];
  questions: Bullet[];
  delta?: { gone: string[]; new: string[] };  // only when the head moved
};
```

## area (a "go deeper" lane)

```ts
type Area = {
  area: string;      // the id of an area in the saved impact.json
  summary: Bullet[];
  changes: Graph;
  impact: Graph & { text?: Bullet[] };
  risks: Risk[];
};
```

`render.ts merge-area` folds it into `impact.json`. Nodes and edges already there are kept once, each `summary` bullet gets the area's label as a prefix, and a risk whose `id` is already taken gets the area's id as a prefix.

Briefs saved before the bullets hold one string in these fields. `report` and `merge-area` still render them, as one bullet each.

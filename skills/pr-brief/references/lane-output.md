# Lane output schemas

The lanes and the parent write JSON, and `scripts/render.ts` turns it into the report and its diagrams. `render.ts check <kind> <file>` names every field that doesn't match. A complete worked example of each file is in `scripts/test/fixtures/lanes/`.

Shared types:

```ts
type Level = "high" | "medium" | "low";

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
  detail: string;        // how it breaks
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
  why: string;                 // 2 to 5 sentences
  gaps?: string[];             // where the diff departs from the intent
  sources?: { label: string; url?: string; read: boolean; note?: string }[];
};
```

## impact (the impact lane)

```ts
type Impact = {
  summary: string;             // what changes, for "What changes"
  areas: { id: string; label: string; paths: string[]; analyzed: boolean }[];
  changes: Graph;              // "What changes" diagram
  impact: Graph & { text: string };  // "Impact" prose and diagram
  risks: Risk[];               // "Where it could break"
};
```

`areas[].paths` are path prefixes from the repo root, such as `src/billing/`. The script uses them to count lines per area for the size tag and the size chart. A file outside every area counts under its top two folders.

## parent (written by the parent)

```ts
type Parent = {
  tldr: string;                         // 2 or 3 sentences
  risk: { level: Level; reason: string };  // the rubric in report-format.md
  debt: { text: string; where?: string }[];
  look_first: { where: string; why: string }[];
  questions: string[];
  delta?: { gone: string[]; new: string[] };  // only when the head moved
};
```

## area (a "go deeper" lane)

```ts
type Area = {
  area: string;      // the id of an area in the saved impact.json
  summary: string;
  changes: Graph;
  impact: Graph & { text?: string };
  risks: Risk[];
};
```

`render.ts merge-area` folds it into `impact.json`. Nodes and edges already there are kept once, and a risk whose `id` is already taken gets the area's id as a prefix.

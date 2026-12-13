// Turn the lanes' JSON into the brief report: report.md with Mermaid
// diagrams, chat.md with one-line diagram summaries, report.html, and
// state.json. Every diagram is built here, with escaped labels, so a model
// never writes Mermaid by hand.
//
// Usage: node-ts render.ts <command> [args...]
//   check <intent|impact|parent|area> <file.json>
//       Print each schema error, including bullets over their word limit.
//       Exit 1 when there is one.
//   report --inputs DIR --lanes DIR --stage DIR --folder DIR [--previous DIR]
//       inputs holds meta.env, numstat.z and threads.json from prepare.sh.
//       lanes holds intent.json, impact.json and parent.json.
//       previous is the last saved brief (the MR folder's current/).
//       Writes report.md, chat.md, report.html, state.json and copies of the
//       inputs it used into stage.
//   merge-area --impact FILE --area FILE --out FILE
//       Fold a "go deeper" result into an impact.json.
//
// The schemas are in ../references/lane-output.md.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export type Level = "high" | "medium" | "low";
export type Status = "added" | "modified" | "deleted" | "context";
export type GNode = { id: string; label: string; status?: Status; risk?: Level | "none"; area?: string };
export type GEdge = { from: string; to: string; change?: "added" | "removed" | "kept"; label?: string };
export type Graph = { nodes: GNode[]; edges: GEdge[] };
export type Bullet = string | { point: string; more: string[] };
export type Flow = {
  participants: { id: string; label: string }[];
  steps: { from: string; to: string; text: string; fails?: boolean }[];
};
export type Risk = {
  id: string;
  title: string;
  detail: Bullet[];
  check?: string;
  where: string;
  severity: Level;
  confidence: Level;
  verified: boolean;
  area?: string;
  already_raised?: string;
  flow?: Flow;
};
export type Area = { id: string; label: string; paths: string[]; analyzed: boolean };
export type Source = { label: string; url?: string; read: boolean; note?: string };
export type Intent = {
  why: Bullet[];
  gaps?: Bullet[];
  sources?: Source[];
};
export type Impact = {
  summary: Bullet[];
  areas: Area[];
  changes: Graph;
  impact: Graph & { text: Bullet[] };
  risks: Risk[];
};
export type Parent = {
  tldr: Bullet[];
  risk: { level: Level; reason: string };
  debt: { text: string; where?: string }[];
  look_first: { where: string; why: string }[];
  questions: Bullet[];
  delta?: { gone: string[]; new: string[] };
};
export type Deeper = {
  area: string;
  summary: Bullet[];
  changes: Graph;
  impact: Graph & { text?: Bullet[] };
  risks: Risk[];
};
export type Thread = {
  id: string;
  author: string;
  resolvable: boolean;
  resolved: boolean;
  summary: string;
  url: string;
};
export type Meta = Record<string, string>;

const LEVELS = ["high", "medium", "low"];
const STATUSES = ["added", "modified", "deleted", "context"];

// ---------- schema checks ----------

type Errors = string[];
const isObj = (v: unknown): v is Record<string, unknown> =>
  v !== null && typeof v === "object" && !Array.isArray(v);
const need = (e: Errors, at: string, ok: boolean, what: string) => {
  if (!ok) e.push(`${at}: ${what}`);
};
const isStr = (v: unknown) => typeof v === "string" && v.trim() !== "";
const strList = (e: Errors, at: string, v: unknown) => {
  need(e, at, Array.isArray(v) && v.every((x) => typeof x === "string"), "must be a list of strings");
};

export const LIMITS = { bullet: 35, title: 14, phrase: 15, tldr: 3, lookFirst: 5 };
const wordCount = (s: string) => s.trim().split(/\s+/).length;

const isBullet = (b: unknown) =>
  isStr(b) || (isObj(b) && isStr(b.point) && Array.isArray(b.more) && b.more.length > 0 && b.more.every(isStr));
const bulletItems = (e: Errors, at: string, v: unknown) => {
  if (!Array.isArray(v)) return void e.push(`${at}: must be a list of bullets`);
  v.forEach((b, i) => need(e, `${at}[${i}]`, isBullet(b), 'must be a string, or { "point": string, "more": [strings] }'));
};
const bullets = (e: Errors, at: string, v: unknown) => {
  if (!Array.isArray(v) || v.length === 0) return void e.push(`${at}: must be a non-empty list of bullets`);
  bulletItems(e, at, v);
};

function checkGraph(e: Errors, at: string, g: unknown, kind: "changes" | "impact") {
  if (!isObj(g)) return void e.push(`${at}: must be an object with nodes and edges`);
  const ids = new Set<string>();
  if (!Array.isArray(g.nodes)) e.push(`${at}.nodes: must be a list`);
  else
    g.nodes.forEach((n, i) => {
      const a = `${at}.nodes[${i}]`;
      if (!isObj(n)) return void e.push(`${a}: must be an object`);
      need(e, a, isStr(n.id), "id must be a non-empty string");
      need(e, a, isStr(n.label), "label must be a non-empty string");
      if (typeof n.id === "string") {
        need(e, a, !ids.has(n.id), `id ${n.id} is used twice`);
        ids.add(n.id);
      }
      if (kind === "changes") need(e, a, STATUSES.includes(n.status as string), `status must be one of ${STATUSES.join(", ")}`);
      else need(e, a, [...LEVELS, "none"].includes(n.risk as string), "risk must be high, medium, low or none");
    });
  if (!Array.isArray(g.edges)) e.push(`${at}.edges: must be a list`);
  else
    g.edges.forEach((x, i) => {
      const a = `${at}.edges[${i}]`;
      if (!isObj(x)) return void e.push(`${a}: must be an object`);
      need(e, a, ids.has(x.from as string), `from ${String(x.from)} is not a node id`);
      need(e, a, ids.has(x.to as string), `to ${String(x.to)} is not a node id`);
      if (x.change !== undefined) need(e, a, ["added", "removed", "kept"].includes(x.change as string), "change must be added, removed or kept");
    });
}

function checkRisks(e: Errors, at: string, v: unknown) {
  if (!Array.isArray(v)) return void e.push(`${at}: must be a list`);
  const ids = new Set<string>();
  v.forEach((r, i) => {
    const a = `${at}[${i}]`;
    if (!isObj(r)) return void e.push(`${a}: must be an object`);
    for (const k of ["id", "title", "where"]) need(e, a, isStr(r[k]), `${k} must be a non-empty string`);
    bullets(e, `${a}.detail`, r.detail);
    if (r.check !== undefined) need(e, a, isStr(r.check), "check must be a non-empty string");
    need(e, a, LEVELS.includes(r.severity as string), "severity must be high, medium or low");
    need(e, a, LEVELS.includes(r.confidence as string), "confidence must be high, medium or low");
    need(e, a, typeof r.verified === "boolean", "verified must be true or false");
    if (typeof r.id === "string") {
      need(e, a, !ids.has(r.id), `id ${r.id} is used twice`);
      ids.add(r.id);
    }
    if (r.already_raised !== undefined) need(e, a, isStr(r.already_raised), "already_raised must be a link");
    if (r.flow !== undefined) {
      const f = r.flow;
      if (!isObj(f) || !Array.isArray(f.participants) || !Array.isArray(f.steps))
        return void e.push(`${a}.flow: must have participants and steps lists`);
      const pids = new Set<string>();
      f.participants.forEach((p, j) => {
        need(e, `${a}.flow.participants[${j}]`, isObj(p) && isStr(p.id) && isStr(p.label), "needs id and label");
        if (isObj(p) && typeof p.id === "string") pids.add(p.id);
      });
      f.steps.forEach((s, j) => {
        const b = `${a}.flow.steps[${j}]`;
        if (!isObj(s)) return void e.push(`${b}: must be an object`);
        need(e, b, pids.has(s.from as string) && pids.has(s.to as string), "from and to must be participant ids");
        need(e, b, isStr(s.text), "text must be a non-empty string");
      });
    }
  });
}

export function shape(kind: string, v: unknown): Errors {
  const e: Errors = [];
  if (!isObj(v)) return [`${kind}: must be a JSON object`];
  if (kind === "intent") {
    bullets(e, "why", v.why);
    if (v.gaps !== undefined) bulletItems(e, "gaps", v.gaps);
    if (v.sources !== undefined) {
      if (!Array.isArray(v.sources)) e.push("sources: must be a list");
      else
        v.sources.forEach((s, i) =>
          need(e, `sources[${i}]`, isObj(s) && isStr(s.label) && typeof s.read === "boolean", "needs label and read"),
        );
    }
  } else if (kind === "impact") {
    bullets(e, "summary", v.summary);
    if (!Array.isArray(v.areas) || v.areas.length === 0) e.push("areas: must be a non-empty list");
    else
      v.areas.forEach((a, i) => {
        const at = `areas[${i}]`;
        if (!isObj(a)) return void e.push(`${at}: must be an object`);
        need(e, at, isStr(a.id) && isStr(a.label), "needs id and label");
        strList(e, `${at}.paths`, a.paths);
        need(e, at, typeof a.analyzed === "boolean", "analyzed must be true or false");
      });
    checkGraph(e, "changes", v.changes, "changes");
    checkGraph(e, "impact", v.impact, "impact");
    if (isObj(v.impact)) bullets(e, "impact.text", v.impact.text);
    checkRisks(e, "risks", v.risks);
  } else if (kind === "parent") {
    bullets(e, "tldr", v.tldr);
    need(e, "risk", isObj(v.risk) && LEVELS.includes(v.risk.level as string) && isStr(v.risk.reason), "needs level (high, medium, low) and reason");
    if (!Array.isArray(v.debt)) e.push("debt: must be a list");
    else v.debt.forEach((d, i) => need(e, `debt[${i}]`, isObj(d) && isStr(d.text), "needs text"));
    if (!Array.isArray(v.look_first)) e.push("look_first: must be a list");
    else v.look_first.forEach((d, i) => need(e, `look_first[${i}]`, isObj(d) && isStr(d.where) && isStr(d.why), "needs where and why"));
    bulletItems(e, "questions", v.questions);
    if (v.delta !== undefined) {
      if (!isObj(v.delta)) e.push("delta: must be an object");
      else {
        strList(e, "delta.gone", v.delta.gone);
        strList(e, "delta.new", v.delta.new);
      }
    }
  } else if (kind === "area") {
    need(e, "area", isStr(v.area), "must name the area id");
    bullets(e, "summary", v.summary);
    checkGraph(e, "changes", v.changes, "changes");
    checkGraph(e, "impact", v.impact, "impact");
    if (isObj(v.impact) && v.impact.text !== undefined) bullets(e, "impact.text", v.impact.text);
    checkRisks(e, "risks", v.risks);
  } else e.push(`unknown kind ${kind}: use intent, impact, parent or area`);
  return e;
}

function overLimits(kind: string, v: Record<string, unknown>): Errors {
  const e: Errors = [];
  const capWords = (at: string, s: unknown, max: number) => {
    if (typeof s === "string" && wordCount(s) > max) e.push(`${at}: ${wordCount(s)} words, over the ${max}-word limit`);
  };
  const capBullets = (at: string, items: unknown, most = Infinity) => {
    if (!Array.isArray(items)) return;
    if (items.length > most) e.push(`${at}: ${items.length} bullets, over the limit of ${most}`);
    items.forEach((b, i) => {
      if (!isObj(b)) return capWords(`${at}[${i}]`, b, LIMITS.bullet);
      capWords(`${at}[${i}].point`, b.point, LIMITS.bullet);
      if (Array.isArray(b.more)) b.more.forEach((m, j) => capWords(`${at}[${i}].more[${j}]`, m, LIMITS.bullet));
    });
  };
  const each = (items: unknown, fn: (x: Record<string, unknown>, i: number) => void) => {
    if (Array.isArray(items)) items.forEach((x, i) => isObj(x) && fn(x, i));
  };
  if (kind === "intent") {
    capBullets("why", v.why);
    capBullets("gaps", v.gaps);
    each(v.sources, (s, i) => capWords(`sources[${i}].note`, s.note, LIMITS.phrase));
  } else if (kind === "impact" || kind === "area") {
    capBullets("summary", v.summary);
    if (isObj(v.impact)) capBullets("impact.text", v.impact.text);
    each(v.risks, (r, i) => {
      capWords(`risks[${i}].title`, r.title, LIMITS.title);
      capBullets(`risks[${i}].detail`, r.detail);
      capWords(`risks[${i}].check`, r.check, LIMITS.bullet);
    });
  } else if (kind === "parent") {
    capBullets("tldr", v.tldr, LIMITS.tldr);
    if (isObj(v.risk)) capWords("risk.reason", v.risk.reason, LIMITS.phrase);
    each(v.debt, (d, i) => capWords(`debt[${i}].text`, d.text, LIMITS.bullet));
    if (Array.isArray(v.look_first) && v.look_first.length > LIMITS.lookFirst)
      e.push(`look_first: ${v.look_first.length} places, over the limit of ${LIMITS.lookFirst}`);
    each(v.look_first, (d, i) => capWords(`look_first[${i}].why`, d.why, LIMITS.bullet));
    capBullets("questions", v.questions);
    if (isObj(v.delta)) {
      capBullets("delta.gone", v.delta.gone);
      capBullets("delta.new", v.delta.new);
    }
  }
  return e;
}

export function check(kind: string, v: unknown): Errors {
  const errors = shape(kind, v);
  return isObj(v) ? [...errors, ...overLimits(kind, v)] : errors;
}

export function upgradeBrief(v: unknown): unknown {
  if (!isObj(v)) return v;
  const asList = (x: unknown) => (typeof x === "string" ? [x] : x);
  const out: Record<string, unknown> = { ...v };
  for (const k of ["why", "summary", "tldr"]) if (k in v) out[k] = asList(v[k]);
  if (isObj(v.impact) && "text" in v.impact) out.impact = { ...v.impact, text: asList(v.impact.text) };
  if (Array.isArray(v.risks)) out.risks = v.risks.map((r) => (isObj(r) ? { ...r, detail: asList(r.detail) } : r));
  return out;
}

// ---------- Mermaid ----------

const clip = (s: string, n = 60) => {
  const one = s.replace(/[\r\n\t]+/g, " ").trim();
  return one.length > n ? `${one.slice(0, n - 1)}…` : one;
};

const code10 = (c: string) => `#${c.charCodeAt(0)};`;

/** Mermaid entity codes, in one pass, for every character that can end or change a label. */
export const ent = (s: string) => clip(s).replace(/[#"<>`|;&%]/g, code10) || "?";

/** Labels in sequence diagrams also break on separators that flowcharts allow. */
export const seqEnt = (s: string) => clip(s).replace(/[#"<>`|;&:,+%{}[\]=-]/g, code10) || "?";

const STATUS_CLASS: Record<Status, string> = {
  added: "fill:#d3f9d8,stroke:#2b8a3e,color:#1b4332",
  modified: "fill:#fff3bf,stroke:#e67700,color:#5c3c00",
  deleted: "fill:#ffe3e3,stroke:#c92a2a,color:#5c0011,stroke-dasharray:4 3",
  context: "fill:#f1f3f5,stroke:#868e96,color:#343a40",
};
const RISK_CLASS: Record<string, string> = {
  high: "fill:#ffe3e3,stroke:#c92a2a,color:#5c0011",
  medium: "fill:#fff3bf,stroke:#e67700,color:#5c3c00",
  low: "fill:#e7f5ff,stroke:#1971c2,color:#0b3d75",
  none: "fill:#f1f3f5,stroke:#868e96,color:#343a40",
};

function flowchart(g: Graph, classOf: (n: GNode) => string, classes: Record<string, string>, extra: string[] = []): string | null {
  if (g.nodes.length < 3) return null;
  const id = new Map(g.nodes.map((n, i) => [n.id, `n${i}`]));
  const lines = ["flowchart LR"];
  for (const n of g.nodes) lines.push(`  ${id.get(n.id)}["${ent(n.label)}"]`);
  for (const e of g.edges) {
    const a = id.get(e.from);
    const b = id.get(e.to);
    if (!a || !b) continue;
    const text = e.label ? ent(e.label) : e.change === "added" ? "new" : e.change === "removed" ? "removed" : "";
    const arrow = e.change === "removed" ? "-.->" : e.change === "added" ? "==>" : "-->";
    lines.push(text ? `  ${a} ${arrow}|"${text}"| ${b}` : `  ${a} ${arrow} ${b}`);
  }
  const used = new Map<string, string[]>();
  for (const n of g.nodes) {
    const c = classOf(n);
    used.set(c, [...(used.get(c) ?? []), id.get(n.id) as string]);
  }
  for (const [c, ids] of used) lines.push(`  classDef ${c} ${classes[c]}`, `  class ${ids.join(",")} ${c}`);
  lines.push(...extra);
  return lines.join("\n");
}

export const changesChart = (g: Graph) =>
  flowchart(g, (n) => n.status ?? "context", STATUS_CLASS);

export const impactChart = (g: Graph, changed: Set<string>) => {
  const id = new Map(g.nodes.map((n, i) => [n.id, `n${i}`]));
  const marked = g.nodes.filter((n) => changed.has(n.id)).map((n) => id.get(n.id));
  const extra = marked.length ? ["  classDef changed stroke-width:3px", `  class ${marked.join(",")} changed`] : [];
  return flowchart(g, (n) => n.risk ?? "none", RISK_CLASS, extra);
};

export function flowChart(f: Flow): string | null {
  if (f.participants.length < 3) return null;
  const id = new Map(f.participants.map((p, i) => [p.id, `p${i}`]));
  const lines = ["sequenceDiagram"];
  for (const p of f.participants) lines.push(`  participant ${id.get(p.id)} as ${seqEnt(p.label)}`);
  for (const s of f.steps) {
    const a = id.get(s.from);
    const b = id.get(s.to);
    if (!a || !b) continue;
    lines.push(`  ${a}${s.fails ? "-x" : "->>"}${b}: ${seqEnt(s.text)}`);
  }
  return lines.join("\n");
}

// ---------- size ----------

const EXCLUDED = [
  /(^|\/)(package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml|bun\.lockb?|Cargo\.lock|Gemfile\.lock|poetry\.lock|Pipfile\.lock|uv\.lock|composer\.lock|go\.sum|Podfile\.lock|pubspec\.lock|mix\.lock|flake\.lock|packages\.lock\.json)$/,
  /(^|\/)__snapshots__\//,
  /\.snap$/,
  /\.min\.(js|css)$/,
  /\.map$/,
  /(^|\/)(dist|build|generated|__generated__)\//,
  /\.generated\./,
  /\.(g|freezed)\.dart$/,
  /\.pb\.go$/,
  /_pb2(_grpc)?\.py$/,
];
export const excluded = (p: string) => EXCLUDED.some((r) => r.test(p));

export type FileStat = { path: string; lines: number };

/** Parses `git diff --numstat -z -M` output. Binary files count as 0 lines. */
export function parseNumstat(raw: string): FileStat[] {
  const parts = raw.split("\0");
  const out: FileStat[] = [];
  for (let i = 0; i < parts.length; i++) {
    const head = parts[i];
    if (!head) continue;
    const m = head.match(/^(\d+|-)\t(\d+|-)\t(.*)$/s);
    if (!m) continue;
    let file = m[3];
    if (file === "") {
      i += 2;
      file = parts[i] ?? "";
    }
    const lines = (m[1] === "-" ? 0 : Number(m[1])) + (m[2] === "-" ? 0 : Number(m[2]));
    out.push({ path: file, lines });
  }
  return out;
}

const underPrefix = (file: string, prefix: string) => {
  const p = prefix.replace(/^\.?\/+/, "");
  if (p === "" || p === ".") return true;
  return p.endsWith("/") ? file.startsWith(p) : file === p || file.startsWith(`${p}/`);
};

export function areaOf(file: string, areas: Area[]): { id: string; label: string } {
  let best: { id: string; label: string; len: number } | null = null;
  for (const a of areas)
    for (const p of a.paths)
      if (underPrefix(file, p) && (!best || p.length > best.len)) best = { id: a.id, label: a.label, len: p.length };
  if (best) return best;
  const dir = file.split("/").slice(0, -1).slice(0, 2).join("/");
  return { id: `other:${dir}`, label: dir || "(root)" };
}

export function sizeLabel(lines: number, areas: number): "S" | "M" | "L" | "XL" {
  if (lines < 100 && areas <= 1) return "S";
  if (lines < 400 && areas <= 3) return "M";
  if (lines < 1000) return "L";
  return "XL";
}

export function sizeOf(files: FileStat[], areas: Area[]) {
  const per = new Map<string, { label: string; lines: number }>();
  let lines = 0;
  for (const f of files) {
    if (excluded(f.path) || f.lines === 0) continue;
    lines += f.lines;
    const a = areaOf(f.path, areas);
    const row = per.get(a.id) ?? { label: a.label, lines: 0 };
    row.lines += f.lines;
    per.set(a.id, row);
  }
  const rows = [...per.entries()].map(([id, r]) => ({ id, ...r })).sort((a, b) => b.lines - a.lines);
  return { lines, areas: rows.length, label: sizeLabel(lines, rows.length), rows };
}

// ---------- report ----------

export function parseMeta(text: string): Meta {
  const m: Meta = {};
  for (const line of text.split("\n")) {
    const i = line.indexOf("=");
    if (i > 0) m[line.slice(0, i)] = line.slice(i + 1);
  }
  return m;
}

const short = (sha: string | undefined) => (sha ?? "").slice(0, 8);
const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;
const code = (s: string) => `\`${s.replace(/`/g, "'")}\``;

type Section = { md: string; chat: string };
const text = (s: string): Section => ({ md: s, chat: s });
const list = (items: string[]) => items.map((s) => `- ${s}`).join("\n");
const pointOf = (b: Bullet) => (typeof b === "string" ? b : b.point);
const bulleted = (items: Bullet[]): Section => ({
  md: items
    .map((b) =>
      typeof b === "string"
        ? `- ${b}`
        : `- ${b.point}\n  <details><summary>More</summary>\n\n${b.more.map((m) => `  - ${m}`).join("\n")}\n\n  </details>`,
    )
    .join("\n"),
  chat: list(items.map(pointOf)),
});
const cat = (...parts: (string | Section)[]): Section => ({
  md: parts.map((p) => (typeof p === "string" ? p : p.md)).join(""),
  chat: parts.map((p) => (typeof p === "string" ? p : p.chat)).join(""),
});
const cell = (s: string) => s.replace(/[\r\n]+/g, " ").replace(/\|/g, "\\|");
const TOP_AREAS = 12;
const BAR_CHARS = 20;
const FULL_BLOCK = "█";
const PARTIAL_BLOCKS = "▏▎▍▌▋▊▉";
export function sizeTable(rows: { label: string; lines: number }[]): string | null {
  if (rows.length < 3) return null;
  const top = rows.slice(0, TOP_AREAS);
  const rest = rows.slice(TOP_AREAS);
  if (rest.length) top.push({ label: `Other (${plural(rest.length, "area")})`, lines: rest.reduce((n, r) => n + r.lines, 0) });
  const most = Math.max(...top.map((r) => r.lines), 1);
  const bar = (n: number) => {
    const eighths = Math.max(1, Math.round((n / most) * BAR_CHARS * 8));
    return FULL_BLOCK.repeat(Math.floor(eighths / 8)) + (eighths % 8 ? PARTIAL_BLOCKS[(eighths % 8) - 1] : "");
  };
  return ["| Area | Lines | |", "|---|--:|---|", ...top.map((r) => `| ${cell(r.label) || "?"} | ${r.lines} | ${bar(r.lines)} |`)].join("\n");
}

const diagram = (mermaid: string | null, summary: string): Section | null =>
  mermaid ? { md: `\`\`\`mermaid\n${mermaid}\n\`\`\``, chat: `_Diagram: ${summary} (in report.html)._` } : null;

function graphSummary(g: Graph, what: string) {
  const counts = new Map<string, number>();
  for (const n of g.nodes) {
    const k = n.status ?? n.risk ?? "context";
    counts.set(k, (counts.get(k) ?? 0) + 1);
  }
  const parts = [...counts.entries()].map(([k, n]) => `${n} ${k}`);
  return `${plural(g.nodes.length, what)} (${parts.join(", ")})`;
}

function sources(all: Source[]): Section {
  const unread = all.filter((s) => !s.read);
  const head = `Sources: ${all.length - unread.length} read${unread.length ? `, ${unread.length} not read` : ""}`;
  const items = all.map((s) => {
    const label = s.url ? `[${s.label}](<${s.url}>)` : s.label;
    return `${label}${s.read ? "" : " (not read)"}${s.note ? `: ${s.note}` : ""}`;
  });
  const missing = unread.map((s) => (s.note ? `${s.label} (${s.note})` : s.label)).join("; ");
  return {
    md: `<details>\n<summary>${head}</summary>\n\n${list(items)}\n\n</details>`,
    chat: `${head}${missing ? `. Not read: ${missing}` : ""}. The full list is in report.html.`,
  };
}

export type Built = { md: string; chat: string; state: Record<string, unknown> };

export function build(opts: {
  meta: Meta;
  intent: Intent;
  impact: Impact;
  parent: Parent;
  files: FileStat[];
  threads: Thread[];
  previousThreads: Thread[] | null;
  htmlPath: string;
  now: Date;
}): Built {
  const { meta, intent, impact, parent, threads } = opts;
  const size = sizeOf(opts.files, impact.areas);
  const lineCount = new Map(size.rows.map((r) => [r.id, r.lines]));
  const ref = meta.kind === "mr" ? `!${meta.number}` : `#${meta.number}`;
  const out: Section[] = [];
  const push = (s: Section | null) => s && out.push(s);

  push(text(`# ${ref} ${meta.title ?? ""}`.trim()));
  push(
    text(
      [
        meta.web_url,
        `head ${code(short(meta.head_sha))}`,
        `base ${code(short(meta.base_sha))}`,
        `briefed ${opts.now.toISOString().slice(0, 16).replace("T", " ")} UTC`,
      ]
        .filter(Boolean)
        .join(" · "),
    ),
  );
  if (meta.state === "merged" || meta.state === "closed")
    push(text(`> This ${meta.kind === "mr" ? "MR" : "PR"} is already ${meta.state}.`));
  if (meta.draft === "yes") push(text("> Draft."));
  const notAnalyzed = impact.areas.filter((a) => !a.analyzed);
  if (notAnalyzed.length) push(text(`> Partial brief: ${plural(notAnalyzed.length, "area")} not analyzed. See "Not analyzed".`));

  if (meta.delta_from) {
    const head =
      meta.force_push === "yes"
        ? "force-pushed"
        : meta.commits_since
          ? `${plural(Number(meta.commits_since), "commit")}, no force-push`
          : "head moved";
    const lines = [`## Since last brief (${head})`];
    for (const g of parent.delta?.gone ?? []) lines.push(`- Gone: ${g}`);
    for (const n of parent.delta?.new ?? []) lines.push(`- New: ${n}`);
    if (opts.previousThreads) {
      const before = new Map(opts.previousThreads.map((t) => [t.id, t]));
      const resolved = threads.filter((t) => t.resolved && before.get(t.id) && !before.get(t.id)?.resolved).length;
      const opened = threads.filter((t) => !before.has(t.id)).length;
      lines.push(`- Threads: ${resolved} resolved, ${opened} new`);
    }
    if (lines.length === 1) lines.push("- No change in risks.");
    push(text(lines.join("\n")));
  }

  const tag = `Size ${size.label} (${plural(size.lines, "line")}, ${plural(size.areas, "area")}) · Risk ${parent.risk.level}: ${parent.risk.reason}`;
  push(cat(`## TL;DR\n${code(tag)}\n\n`, bulleted(parent.tldr)));
  const sizes = sizeTable(size.rows);
  if (sizes) push(text(sizes));

  push(
    cat(
      "## Why\n",
      bulleted(intent.why),
      ...(intent.gaps?.length ? ["\n\n### Gaps between the intent and the diff\n", bulleted(intent.gaps)] : []),
    ),
  );
  if (intent.sources?.length) push(sources(intent.sources));

  push(cat("## What changes\n", bulleted(impact.summary)));
  push(diagram(changesChart(impact.changes), graphSummary(impact.changes, "module")));

  push(cat("## Impact\n", bulleted(impact.impact.text)));
  const changed = new Set(impact.changes.nodes.filter((n) => n.status !== "context").map((n) => n.id));
  push(diagram(impactChart(impact.impact, changed), graphSummary(impact.impact, "node")));

  const risks = [...impact.risks].sort((a, b) => LEVELS.indexOf(a.severity) - LEVELS.indexOf(b.severity));
  if (risks.length === 0) push(text("## Where it could break\nNo risk found beyond the diff."));
  else {
    const rows = risks.map(
      (r, i) => `| ${i + 1} | ${cell(r.title)} | ${r.severity} | ${r.confidence}${r.verified ? ", verified" : ""} |`,
    );
    push(text(["## Where it could break", "| # | Risk | Severity | Confidence |", "|---|---|---|---|", ...rows].join("\n")));
    risks.forEach((r, i) => {
      const facts = [code(r.where), `severity ${r.severity}`, `confidence ${r.confidence}`, r.verified ? "verified" : "unverified"];
      if (r.already_raised) facts.push(`[already raised](<${r.already_raised}>)`);
      const body = [...r.detail, ...(r.check ? [`To check: ${r.check}`] : [])];
      push(cat(`### ${i + 1}. ${r.title}\n${facts.join(" · ")}\n\n`, bulleted(body)));
      if (r.severity === "high" && r.flow) push(diagram(flowChart(r.flow), `the failing path for "${clip(r.title, 50)}"`));
    });
  }

  push(
    text(
      parent.debt.length
        ? `## Tech debt added\n${parent.debt.map((d) => `- ${d.text}${d.where ? ` (${code(d.where)})` : ""}`).join("\n")}`
        : "## Tech debt added\nNone found.",
    ),
  );

  const look = ["## Where to look"];
  if (parent.look_first.length) look.push(list(parent.look_first.map((l) => `${code(l.where)}: ${l.why}`)));
  const open = threads.filter((t) => t.resolvable && !t.resolved);
  if (meta.threads === "unavailable") look.push("The review threads couldn't be read in this run.");
  else if (open.length)
    look.push(`### Open threads (${open.length})\n${list(open.map((t) => `${t.author}: ${t.summary}${t.url ? ` (${t.url})` : ""}`))}`);
  if (meta.threads_truncated === "yes") look.push("Only the first page of threads was read; the PR has more.");
  push(
    cat(
      look.join("\n\n"),
      ...(parent.questions.length ? ["\n\n### Questions for the author\n", bulleted(parent.questions)] : []),
    ),
  );

  if (notAnalyzed.length)
    push(
      text(
        `## Not analyzed\n${notAnalyzed
          .map((a) => `- ${a.label} (${plural(lineCount.get(a.id) ?? 0, "line")}). Say "go deeper on ${a.label}".`)
          .join("\n")}`,
      ),
    );

  const md = `${out.map((s) => s.md).join("\n\n")}\n`;
  const chat = `${out.map((s) => s.chat).join("\n\n")}\n\nFull report with diagrams: ${opts.htmlPath}\n`;
  const state = {
    schema: 1,
    host: meta.host,
    repo: meta.repo,
    number: meta.number,
    kind: meta.kind,
    platform: meta.platform,
    web_url: meta.web_url,
    title: meta.title,
    head_sha: meta.head_sha,
    base_sha: meta.base_sha,
    target_branch: meta.target_branch,
    target_sha: meta.target_sha,
    briefed_at: opts.now.toISOString(),
    size: { label: size.label, lines: size.lines, areas: size.areas },
    risk: parent.risk,
    analyzed: impact.areas.filter((a) => a.analyzed).map((a) => a.id),
    not_analyzed: notAnalyzed.map((a) => a.id),
  };
  return { md, chat, state };
}

const escapeHtml = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function html(template: string, title: string, md: string): string {
  const json = JSON.stringify(md).replace(/</g, "\\u003c").replace(/\u2028/g, "\\u2028").replace(/\u2029/g, "\\u2029");
  // One pass, so a placeholder inside the title is never filled in turn.
  return template.replace(/\{\{(TITLE|REPORT_JSON)\}\}/g, (_, key) => (key === "TITLE" ? escapeHtml(title) : json));
}

// ---------- merge-area ----------

const labeled = (label: string, b: Bullet): Bullet =>
  typeof b === "string" ? `${label}: ${b}` : { ...b, point: `${label}: ${b.point}` };

export function mergeArea(impact: Impact, deeper: Deeper): Impact {
  const area = impact.areas.find((a) => a.id === deeper.area);
  if (!area) throw new Error(`area ${deeper.area} is not in impact.json`);
  const mergeGraph = (into: Graph, from: Graph): Graph => {
    const ids = new Set(into.nodes.map((n) => n.id));
    const nodes = [...into.nodes, ...from.nodes.filter((n) => !ids.has(n.id))];
    const seen = new Set(into.edges.map((e) => `${e.from}\0${e.to}`));
    const edges = [...into.edges, ...from.edges.filter((e) => !seen.has(`${e.from}\0${e.to}`))];
    return { nodes, edges };
  };
  const riskIds = new Set(impact.risks.map((r) => r.id));
  const risks = [
    ...impact.risks,
    ...deeper.risks.map((r) => (riskIds.has(r.id) ? { ...r, id: `${deeper.area}:${r.id}` } : r)),
  ];
  return {
    ...impact,
    summary: [...impact.summary, ...deeper.summary.map((b) => labeled(area.label, b))],
    areas: impact.areas.map((a) => (a.id === deeper.area ? { ...a, analyzed: true } : a)),
    changes: mergeGraph(impact.changes, deeper.changes),
    impact: {
      ...mergeGraph(impact.impact, deeper.impact),
      text: [...impact.impact.text, ...(deeper.impact.text ?? [])],
    },
    risks,
  };
}

// ---------- CLI ----------

const fail = (msg: string): never => {
  process.stderr.write(`error: ${msg}\n`);
  process.exit(1);
};

const flags = (argv: string[]) => {
  const out: Record<string, string> = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) fail(`unexpected argument: ${a}`);
    const v = argv[i + 1];
    if (v === undefined || v.startsWith("--")) fail(`${a} needs a value`);
    out[a.slice(2)] = v as string;
    i++;
  }
  return out;
};

const readJson = <T>(file: string): T => {
  try {
    return JSON.parse(fs.readFileSync(file, "utf8")) as T;
  } catch (err) {
    return fail(`cannot read ${file}: ${(err as Error).message}`);
  }
};

const readBrief = <T>(kind: string, file: string): T => {
  const v = upgradeBrief(readJson<unknown>(file));
  const errors = shape(kind, v);
  if (errors.length) fail(`${file} does not match the ${kind} schema:\n  ${errors.join("\n  ")}`);
  return v as T;
};

function main(argv: string[]) {
  const [cmd, ...rest] = argv;
  const here = path.dirname(fileURLToPath(import.meta.url));
  if (cmd === "check") {
    const [kind, file] = rest;
    if (!kind || !file) fail("usage: check <intent|impact|parent|area> <file.json>");
    const errors = check(kind as string, readJson(file as string));
    for (const e of errors) process.stdout.write(`${e}\n`);
    process.exit(errors.length ? 1 : 0);
  }
  if (cmd === "merge-area") {
    const f = flags(rest);
    if (!f.impact || !f.area || !f.out) fail("usage: merge-area --impact FILE --area FILE --out FILE");
    const merged = mergeArea(readBrief<Impact>("impact", f.impact), readBrief<Deeper>("area", f.area));
    fs.writeFileSync(f.out, `${JSON.stringify(merged, null, 2)}\n`);
    return;
  }
  if (cmd === "report") {
    const f = flags(rest);
    for (const k of ["inputs", "lanes", "stage", "folder"]) if (!f[k]) fail(`report needs --${k}`);
    const meta = parseMeta(fs.readFileSync(path.join(f.inputs, "meta.env"), "utf8"));
    const intent = readBrief<Intent>("intent", path.join(f.lanes, "intent.json"));
    const impact = readBrief<Impact>("impact", path.join(f.lanes, "impact.json"));
    const parent = readBrief<Parent>("parent", path.join(f.lanes, "parent.json"));
    const numstat = path.join(f.inputs, "numstat.z");
    const files = fs.existsSync(numstat) ? parseNumstat(fs.readFileSync(numstat, "utf8")) : [];
    const threadsFile = path.join(f.inputs, "threads.json");
    const threads = fs.existsSync(threadsFile) ? readJson<Thread[]>(threadsFile) : [];
    const prevThreads = f.previous ? path.join(f.previous, "threads.json") : "";
    const built = build({
      meta,
      intent,
      impact,
      parent,
      files,
      threads,
      previousThreads: prevThreads && fs.existsSync(prevThreads) ? readJson<Thread[]>(prevThreads) : null,
      htmlPath: path.join(f.folder, "current", "report.html"),
      now: new Date(),
    });
    const template = fs.readFileSync(path.join(here, "..", "templates", "report.html"), "utf8");
    const ref = meta.kind === "mr" ? `!${meta.number}` : `#${meta.number}`;
    fs.mkdirSync(f.stage, { recursive: true });
    fs.writeFileSync(path.join(f.stage, "report.md"), built.md);
    fs.writeFileSync(path.join(f.stage, "chat.md"), built.chat);
    fs.writeFileSync(path.join(f.stage, "report.html"), html(template, `${ref} ${meta.title ?? ""}`.trim(), built.md));
    fs.writeFileSync(path.join(f.stage, "state.json"), `${JSON.stringify(built.state, null, 2)}\n`);
    for (const name of ["intent.json", "impact.json", "parent.json"])
      fs.copyFileSync(path.join(f.lanes, name), path.join(f.stage, name));
    for (const name of ["threads.json", "meta.env"])
      if (fs.existsSync(path.join(f.inputs, name))) fs.copyFileSync(path.join(f.inputs, name), path.join(f.stage, name));
    process.stdout.write(`chat=${path.join(f.stage, "chat.md")}\nsize=${built.state.size ? (built.state.size as { label: string }).label : ""}\n`);
    return;
  }
  fail(`unknown command: ${cmd ?? ""} (see the header of render.ts)`);
}

if (import.meta.main ?? process.argv[1]?.endsWith("render.ts")) main(process.argv.slice(2));

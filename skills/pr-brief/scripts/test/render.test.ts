import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import { before, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  build,
  changesChart,
  check,
  type Deeper,
  excluded,
  flowChart,
  html,
  type Impact,
  impactChart,
  type Intent,
  LIMITS,
  mergeArea,
  type Parent,
  parseNumstat,
  shape,
  sizeLabel,
  sizeOf,
  sizeTable,
  upgradeBrief,
} from "../render.ts";

const here = path.dirname(fileURLToPath(import.meta.url));
const lanes = path.join(here, "fixtures", "lanes");
const load = <T>(name: string): T => JSON.parse(fs.readFileSync(path.join(lanes, name), "utf8")) as T;
const intent = load<Intent>("intent.json");
const impact = load<Impact>("impact.json");
const parent = load<Parent>("parent.json");
const area = load<Deeper>("area.json");

type Mermaid = { parse: (text: string) => Promise<unknown> };
let mermaid: Mermaid;
before(async () => {
  const dir = path.join(
    process.env.XDG_CACHE_HOME ?? path.join(os.homedir(), ".cache"),
    "pr-brief",
    "test-mermaid-11.16.0",
  );
  if (!fs.existsSync(path.join(dir, "node_modules", "mermaid")))
    execFileSync(
      "npm",
      ["install", "--prefix", dir, "--no-audit", "--no-fund", "--save-exact", "mermaid@11.16.0", "jsdom@26.1.0"],
      { stdio: ["ignore", "pipe", "pipe"] },
    );
  const req = createRequire(path.join(dir, "package.json"));
  const { window } = new (req("jsdom").JSDOM)("");
  Object.assign(globalThis, { window, document: window.document, DOMParser: window.DOMParser });
  mermaid = (await import(pathToFileURL(req.resolve("mermaid")).href)).default as Mermaid;
});

test("the fixture lanes match their schemas", () => {
  assert.deepEqual(check("intent", intent), []);
  assert.deepEqual(check("impact", impact), []);
  assert.deepEqual(check("parent", parent), []);
  assert.deepEqual(check("area", area), []);
});

test("check names each broken field", () => {
  const bad = structuredClone(impact);
  bad.changes.edges.push({ from: "verify", to: "nowhere" });
  bad.risks[0].severity = "huge" as never;
  bad.changes.nodes.push({ ...bad.changes.nodes[0] });
  const errors = check("impact", bad);
  assert.ok(errors.some((e) => e.includes("to nowhere is not a node id")), errors.join("\n"));
  assert.ok(errors.some((e) => e.includes("severity")), errors.join("\n"));
  assert.ok(errors.some((e) => e.includes("is used twice")), errors.join("\n"));
  assert.deepEqual(check("parent", { tldr: "x" }).length > 0, true);
});

test("check holds the lanes to short bullets, and rendering accepts a brief saved before them", () => {
  const long = Array.from({ length: LIMITS.bullet + 1 }, (_, i) => `w${i}`).join(" ");
  const errors = check("parent", { ...parent, tldr: ["a", "b", "c", "d"], questions: [long] });
  assert.ok(errors.includes("tldr: 4 bullets, over the limit of 3"), errors.join("\n"));
  assert.ok(errors.includes(`questions[0]: ${LIMITS.bullet + 1} words, over the ${LIMITS.bullet}-word limit`), errors.join("\n"));

  assert.deepEqual(check("intent", { ...intent, gaps: Array.from({ length: 12 }, (_, i) => `Gap ${i}.`) }), []);
  const elaborated = check("intent", { ...intent, why: [{ point: long, more: ["Short.", long] }] });
  assert.ok(elaborated.includes(`why[0].point: ${LIMITS.bullet + 1} words, over the ${LIMITS.bullet}-word limit`), elaborated.join("\n"));
  assert.ok(elaborated.includes(`why[0].more[1]: ${LIMITS.bullet + 1} words, over the ${LIMITS.bullet}-word limit`), elaborated.join("\n"));
  assert.ok(check("intent", { ...intent, why: [{ point: "x", more: [] }] }).some((e) => e.startsWith("why[0]: must be a string, or")));

  const legacy = { ...intent, why: "One paragraph, as briefs were saved before bullets." };
  assert.ok(check("intent", legacy).some((e) => e.startsWith("why: must be a non-empty list")));
  assert.deepEqual(shape("intent", upgradeBrief(legacy)), []);
  assert.deepEqual(shape("intent", { ...intent, gaps: [long] }), []);

  const risk = { ...impact.risks[1], title: long, detail: "One paragraph." };
  const riskErrors = check("impact", { ...impact, risks: [risk] });
  assert.ok(riskErrors.some((e) => e.startsWith("risks[0].title:")), riskErrors.join("\n"));
  assert.ok(riskErrors.some((e) => e.startsWith("risks[0].detail:")), riskErrors.join("\n"));
  assert.deepEqual(shape("impact", upgradeBrief({ ...impact, risks: [risk] })), []);
});

test("the fixture diagrams parse in mermaid 11.16.0", async () => {
  const changed = new Set(impact.changes.nodes.map((n) => n.id));
  const charts = [
    changesChart(impact.changes),
    impactChart(impact.impact, changed),
    flowChart(impact.risks[0].flow!),
  ];
  for (const chart of charts) {
    assert.ok(chart, "a fixture chart was skipped");
    await mermaid.parse(chart);
  }
});

test("diagrams with fewer than three nodes are skipped", () => {
  assert.equal(changesChart({ nodes: impact.changes.nodes.slice(0, 2), edges: [] }), null);
  assert.equal(sizeTable([{ label: "a", lines: 1 }, { label: "b", lines: 2 }]), null);
  assert.equal(flowChart({ participants: [{ id: "a", label: "a" }, { id: "b", label: "b" }], steps: [] }), null);
});

const NASTY = [
  'quote " in it',
  "angle <script>alert(1)</script>",
  "pipe | and semicolon; and hash #1",
  "colon: comma, dash - plus + percent %",
  "braces {x} [y] (z)",
  "backtick ` and ampersand &amp;",
  "arrow --> and ->> and -x",
  "end",
  "note over x: y",
  "classDef x fill:red",
  "%%{init: {}}%%",
  "unicode ✓ café 日本",
  "line\nbreak\ttab",
  "#35; already an entity",
  "a".repeat(200),
];

test("nasty labels still parse in every diagram kind", async () => {
  let seed = 7;
  const pick = () => {
    seed = (seed * 48271) % 2147483647;
    return NASTY[seed % NASTY.length];
  };
  for (let round = 0; round < 40; round++) {
    const nodes = ["a", "b", "c", "d"].map((id) => ({ id, label: pick(), status: "modified" as const, risk: "high" as const }));
    const edges = [
      { from: "a", to: "b", label: pick() },
      { from: "b", to: "c", change: "removed" as const },
      { from: "c", to: "d", change: "added" as const },
    ];
    await mermaid.parse(changesChart({ nodes, edges })!);
    await mermaid.parse(impactChart({ nodes, edges }, new Set(["a"]))!);
    await mermaid.parse(
      flowChart({
        participants: ["a", "b", "c"].map((id) => ({ id, label: pick() })),
        steps: [
          { from: "a", to: "b", text: pick() },
          { from: "b", to: "c", text: pick(), fails: true },
        ],
      })!,
    );
  }
});

test("the size table ranks areas with bars scaled to the largest, and folds the tail", () => {
  const rows = [
    { label: "src/billing", lines: 160 },
    { label: "a | b", lines: 80 },
    { label: "docs", lines: 1 },
  ];
  assert.equal(
    sizeTable(rows),
    ["| Area | Lines | |", "|---|--:|---|", `| src/billing | 160 | ${"█".repeat(20)} |`, `| a \\| b | 80 | ${"█".repeat(10)} |`, "| docs | 1 | ▏ |"].join("\n"),
  );
  const many = Array.from({ length: 15 }, (_, i) => ({ label: `area${i}`, lines: 100 - i }));
  const table = sizeTable(many)!.split("\n");
  assert.equal(table.length, 2 + 13);
  assert.match(table[14], /^\| Other \(3 areas\) \| 261 \| /);
  for (const line of sizeTable(NASTY.map((label, i) => ({ label, lines: 50 - i })))!.split("\n"))
    assert.equal(line.replace(/\\\|/g, "").split("|").length, 5, line);
});

test("size follows the agreed rubric", () => {
  assert.equal(sizeLabel(99, 1), "S");
  assert.equal(sizeLabel(99, 2), "M");
  assert.equal(sizeLabel(100, 1), "M");
  assert.equal(sizeLabel(399, 3), "M");
  assert.equal(sizeLabel(399, 4), "L");
  assert.equal(sizeLabel(999, 9), "L");
  assert.equal(sizeLabel(1000, 1), "XL");
});

test("numstat parsing handles renames and binaries, and size skips lockfiles", () => {
  const raw = "10\t2\tsrc/webhooks/verify.ts\0" + "-\t-\tlogo.png\0" + "3\t1\t\0src/old.ts\0src/billing/new.ts\0" + "500\t0\tpackage-lock.json\0";
  const files = parseNumstat(raw);
  assert.deepEqual(files, [
    { path: "src/webhooks/verify.ts", lines: 12 },
    { path: "logo.png", lines: 0 },
    { path: "src/billing/new.ts", lines: 4 },
    { path: "package-lock.json", lines: 500 },
  ]);
  assert.ok(excluded("web/yarn.lock") && excluded("a/__snapshots__/x.snap") && !excluded("src/lock.ts"));
  const size = sizeOf(files, impact.areas);
  assert.equal(size.lines, 16);
  assert.equal(size.areas, 2);
  assert.equal(size.label, "M");
});

const meta = {
  kind: "mr",
  number: "7",
  title: "Add retries </script><b>",
  web_url: "https://gitlab.com/team/app/-/merge_requests/7",
  head_sha: "1111111111111111111111111111111111111111",
  base_sha: "2222222222222222222222222222222222222222",
  state: "open",
  draft: "no",
};

test("the report has every section in order, and chat has no Mermaid", () => {
  const built = build({
    meta,
    intent,
    impact,
    parent,
    files: [{ path: "src/webhooks/verify.ts", lines: 40 }],
    threads: [
      { id: "d1", author: "review-bot", resolvable: true, resolved: false, summary: "Missing index", url: "u1" },
      { id: "d2", author: "ana", resolvable: true, resolved: true, summary: "Fixed", url: "u2" },
    ],
    previousThreads: null,
    htmlPath: "/data/current/report.html",
    now: new Date("2026-12-01T10:00:00Z"),
  });
  const order = ["## TL;DR", "## Why", "## What changes", "## Impact", "## Where it could break", "## Tech debt added", "## Where to look", "## Not analyzed"];
  let at = -1;
  for (const h of order) {
    const i = built.md.indexOf(h);
    assert.ok(i > at, `${h} is missing or out of order`);
    at = i;
  }
  assert.match(built.md, /Partial brief: 1 area not analyzed/);
  assert.match(built.md, /## TL;DR\n`Size S .*`\n\n- Adds retries/);
  assert.match(built.md, /## Why\n- Payment webhooks fail.*\n- The MR adds/);
  assert.match(built.md, /### Open threads \(1\)\n- review-bot: Missing index \(u1\)/);
  assert.match(built.md, /### Questions for the author\n- Should the shipping route/);
  assert.match(built.md, /\| # \| Risk \| Severity \| Confidence \|\n\|---\|---\|---\|---\|\n\| 1 \| Shipping webhooks fail the new signature check \| high \| high \|\n\| 2 \| The retry loop/);
  assert.match(built.md, /### 1\. Shipping webhooks fail the new signature check\n`src\/webhooks\/verify.ts:12` · severity high · confidence high · unverified · \[already raised\]\(<https:\/\/gitlab.com/);
  assert.match(
    built.md,
    /\n- The middleware checks the payment secret.*\n- Every shipping callback.*\n  <details><summary>More<\/summary>\n\n  - The provider retries a 401.*\n  - Labels for those orders.*\n\n  <\/details>\n- To check: Send a shipping webhook/,
  );
  assert.match(built.chat, /\n- Every shipping callback gets a 401 and never reaches its handler\.\n- To check: Send a shipping webhook/);
  assert.match(built.md, /```mermaid\nsequenceDiagram/);
  assert.match(built.md, /<details>\n<summary>Sources: 2 read, 1 not read<\/summary>\n\n- MR description\n- \[#482\]\(<https:/);
  assert.match(built.chat, /Sources: 2 read, 1 not read\. Not read: PAY-311 \(no Jira connector in this session\)\. The full list is in report.html\./);
  assert.doesNotMatch(built.chat, /<details>/);
  assert.doesNotMatch(built.chat, /```mermaid/);
  assert.match(built.chat, /_Diagram: .* \(in report.html\)\._/);
  assert.match(built.chat, /Full report with diagrams: \/data\/current\/report.html/);
  assert.doesNotMatch(built.md, /Since last brief/);
  assert.equal((built.state.size as { label: string }).label, "S");
});

test("a brief saved before bullets still renders, and a pipe in a risk title keeps the table intact", () => {
  const built = build({
    meta,
    intent: upgradeBrief({ ...intent, why: "One paragraph of why." }) as Intent,
    impact: upgradeBrief({
      ...impact,
      summary: "One paragraph of changes.",
      impact: { ...impact.impact, text: "One paragraph of impact." },
      risks: [{ ...impact.risks[1], title: "retry | backoff", detail: "One paragraph of detail." }],
    }) as Impact,
    parent: upgradeBrief({ ...parent, tldr: "One paragraph of TL;DR." }) as Parent,
    files: [],
    threads: [],
    previousThreads: null,
    htmlPath: "x",
    now: new Date(),
  });
  for (const line of ["- One paragraph of why.", "- One paragraph of changes.", "- One paragraph of impact.", "- One paragraph of TL;DR.", "- One paragraph of detail."])
    assert.ok(built.md.includes(`\n${line}`), line);
  assert.match(built.md, /\| 1 \| retry \\\| backoff \| medium \| medium \|/);
});

test("a moved head adds the delta block with thread changes", () => {
  const built = build({
    meta: { ...meta, delta_from: "3333", force_push: "no", commits_since: "2" },
    intent,
    impact,
    parent: { ...parent, delta: { gone: ["shipping route excluded"], new: ["retry loop has no max"] } },
    files: [],
    threads: [
      { id: "d1", author: "bot", resolvable: true, resolved: true, summary: "x", url: "" },
      { id: "d3", author: "ana", resolvable: true, resolved: false, summary: "y", url: "" },
    ],
    previousThreads: [{ id: "d1", author: "bot", resolvable: true, resolved: false, summary: "x", url: "" }],
    htmlPath: "x",
    now: new Date(),
  });
  assert.match(built.md, /## Since last brief \(2 commits, no force-push\)\n- Gone: shipping route excluded\n- New: retry loop has no max\n- Threads: 1 resolved, 1 new/);
});

test("a title can't fill the report's placeholder", () => {
  const page = html("<title>{{TITLE}}</title><script>{{REPORT_JSON}}</script>", "{{REPORT_JSON}}", "body");
  assert.ok(page.includes("<title>{{REPORT_JSON}}</title>"));
  assert.equal(JSON.parse(page.slice(page.indexOf("<script>") + 8, page.lastIndexOf("</script>"))), "body");
});

test("the HTML page embeds the report as JSON that can't close the script tag", () => {
  const page = html("<title>{{TITLE}}</title><script>{{REPORT_JSON}}</script>", "!7 a </title>", "x </script> y $& $1");
  assert.ok(!page.includes("</script> y"));
  assert.ok(page.includes("<title>!7 a &lt;/title&gt;</title>"));
  const json = page.slice(page.indexOf("<script>") + 8, page.lastIndexOf("</script>"));
  assert.equal(JSON.parse(json), "x </script> y $& $1");
});

test("go deeper folds an area into the impact and marks it analyzed", () => {
  const merged = mergeArea(impact, area);
  assert.deepEqual(check("impact", merged), []);
  assert.equal(merged.areas.find((a) => a.id === "shipping")?.analyzed, true);
  assert.ok(merged.risks.some((r) => r.id === "shipping:retry-cap"));
  assert.deepEqual(merged.summary.slice(-1), ["src/shipping: Shipping now imports the shared middleware through the router."]);
  assert.deepEqual(merged.impact.text.slice(-1), ["Label printing stops when shipping webhooks fail."]);
  assert.throws(() => mergeArea(impact, { ...area, area: "nope" }), /not in impact.json/);
});

async function renderPage(md: string) {
  const dir = path.join(process.env.XDG_CACHE_HOME ?? path.join(os.homedir(), ".cache"), "pr-brief", "test-page");
  if (!fs.existsSync(path.join(dir, "node_modules", "dompurify")))
    execFileSync("npm", ["install", "--prefix", dir, "--no-audit", "--no-fund", "--save-exact", "marked@15.0.12", "dompurify@3.2.6", "jsdom@26.1.0"], {
      stdio: ["ignore", "pipe", "pipe"],
    });
  const req = createRequire(path.join(dir, "package.json"));
  const inline = (file: string) => `<script>${fs.readFileSync(path.join(dir, "node_modules", file), "utf8").replace(/<\/script/gi, "<\\/script")}</script>`;
  const template = fs.readFileSync(path.join(here, "..", "..", "templates", "report.html"), "utf8");
  const page = html(template, "t", md)
    .replace(/<script src="[^"]*marked[^"]*"[^>]*><\/script>/, () => inline("marked/lib/marked.umd.js"))
    .replace(/<script src="[^"]*purify[^"]*"[^>]*><\/script>/, () => inline("dompurify/dist/purify.min.js"))
    .replace(/<script src="[^"]*mermaid[^"]*"[^>]*><\/script>/, "");
  const { JSDOM } = req("jsdom");
  const dom = new JSDOM(page, { runScripts: "dangerously" });
  await new Promise((r) => setTimeout(r, 100));
  return { window: dom.window, report: dom.window.document.getElementById("report") };
}

test("the page drops remote images and styles that quoted PR text could carry", async () => {
  const { window, report } = await renderPage(
    [
      "# !1 x",
      "- bot: ![](https://tracker.example/p.png) and <img src=https://tracker.example/q.png>",
      '- <span style="background:url(https://tracker.example/s.png)">styled</span> <a href="https://ok.example">link</a>',
      "<script>window.ran = true</script>",
      "",
      "<details>\n<summary>Sources: 1 read</summary>\n\n- [#1](<https://ok.example/1>)\n\n</details>",
      "",
      "| # | Risk |\n|---|---|\n| 1 | a \\| b |",
    ].join("\n"),
  );
  assert.match(report.innerHTML, /styled/);
  assert.equal(report.querySelectorAll("img, [style], script").length, 0, report.innerHTML);
  assert.doesNotMatch(report.innerHTML, /tracker\.example/);
  assert.equal(window.ran, undefined);
  assert.equal(report.querySelector("a")?.getAttribute("target"), "_blank");
  assert.equal(report.querySelector("details summary")?.textContent, "Sources: 1 read");
  assert.equal(report.querySelector("details li a")?.getAttribute("href"), "https://ok.example/1");
  assert.deepEqual([...report.querySelectorAll("td")].map((td: { textContent: string }) => td.textContent), ["1", "a | b"]);
});

test("a bullet's more opens collapsed under it on the page", async () => {
  const built = build({ meta, intent, impact, parent, files: [], threads: [], previousThreads: null, htmlPath: "x", now: new Date() });
  const { report } = await renderPage(built.md);
  const more = report.querySelector("li > details");
  assert.equal(more?.open, false);
  assert.equal(more?.querySelector("summary")?.textContent, "More");
  assert.match(more?.parentElement.textContent, /^Every shipping callback gets a 401/);
  assert.deepEqual([...more.querySelectorAll("li")].map((li: { textContent: string }) => li.textContent.slice(0, 26)), ["The provider retries a 401", "Labels for those orders ar"]);
});

test("the page draws the size table's block characters as bars scaled to the widest", async () => {
  const table = sizeTable([
    { label: "src/a", lines: 200 },
    { label: "src/b", lines: 100 },
    { label: "src/c", lines: 50 },
  ])!;
  const { report } = await renderPage(table);
  const widths = [...report.querySelectorAll("td.bar > span")].map((s: { style: { width: string } }) => s.style.width);
  assert.deepEqual(widths, ["100%", "50%", "25%"]);
});

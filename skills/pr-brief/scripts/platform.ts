// JSON plumbing for prepare.sh, lock.sh and save.sh, so the shell scripts
// never parse JSON or rename paths themselves.
//
// Usage: node-ts platform.ts <command> [args...]
//   run-id                             a new ID for one brief or follow-up
//   process-ended <pid>                distinguish a missing process from a denied probe
//   older-than <UTC time> <minutes>    yes only when the time is known to be older
//   url <mr-url>                       host, repo, number, kind, platform of a PR/MR URL
//   remote-key <git-remote-url>        host/repo of a remote, lowercased; empty when local
//   fields <github|gitlab> <mr.json>   normalized MR fields as key=value lines
//   threads <github|gitlab> <raw.json> <web-url> <out.json>
//                                      review threads in one shape for both platforms
//   open-numbers <github|gitlab> <list.json>
//                                      numbers of open PRs/MRs, one per line
//   get <file.json> <dotted.path>      one value, empty when missing
//   rename <from> <to>                 rename(2), which replaces a symlink in one step
//
// Exits 1 on bad input.
import { randomUUID } from "node:crypto";
import fs from "node:fs";

export type Platform = "github" | "gitlab";

export type Thread = {
  id: string;
  author: string;
  resolvable: boolean;
  resolved: boolean;
  summary: string;
  body: string;
  url: string;
  path: string;
  line: number | null;
};

type Json = null | boolean | number | string | Json[] | { [k: string]: Json };
type Obj = { [k: string]: Json };

const fail = (msg: string): never => {
  process.stderr.write(`error: ${msg}\n`);
  process.exit(1);
};

const obj = (v: Json | undefined): Obj =>
  v !== null && typeof v === "object" && !Array.isArray(v) ? v : {};
const arr = (v: Json | undefined): Json[] => (Array.isArray(v) ? v : []);
const str = (v: Json | undefined): string =>
  typeof v === "string" ? v : typeof v === "number" ? String(v) : "";
const oneLine = (s: string) => s.replace(/[\r\n\t]+/g, " ").trim();

/** Splits text that holds several JSON values back to back, as `--paginate` prints them. */
export function parseConcatenated(text: string): Json[] {
  const out: Json[] = [];
  let depth = 0;
  let start = -1;
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inString) {
      if (c === "\\") i++;
      else if (c === '"') inString = false;
      continue;
    }
    if (c === '"') {
      inString = true;
      if (depth === 0 && start === -1) fail("a top-level string is not a page of results");
    } else if (c === "{" || c === "[") {
      if (depth === 0) start = i;
      depth++;
    } else if (c === "}" || c === "]") {
      depth--;
      if (depth === 0) {
        out.push(JSON.parse(text.slice(start, i + 1)));
        start = -1;
      }
    }
  }
  if (depth !== 0) fail("truncated JSON");
  return out;
}

const readJson = (file: string): Json => {
  const text = fs.readFileSync(file, "utf8");
  const values = parseConcatenated(text);
  if (values.length === 0) fail(`no JSON in ${file}`);
  return values.length === 1 ? values[0] : values;
};

/** Every element of every page, for paginated list output. */
const pages = (file: string): Json[] =>
  parseConcatenated(fs.readFileSync(file, "utf8")).flatMap((v) => (Array.isArray(v) ? v : [v]));

export function remoteKey(url: string): string {
  let host = "";
  let path = "";
  const scheme = url.match(/^[a-z][a-z0-9+.-]*:\/\/([^/]*)(\/.*)?$/i);
  if (scheme) {
    if (/^file:/i.test(url)) return "";
    host = scheme[1].replace(/^.*@/, "");
    path = scheme[2] ?? "";
  } else {
    const scp = url.match(/^(?:[^@/]+@)?([^:/]+):(.+)$/);
    if (!scp) return "";
    host = scp[1];
    path = scp[2];
  }
  host = host.replace(/:\d*$/, "").toLowerCase();
  path = path.replace(/^\/+|\/+$/g, "").replace(/\.git$/i, "").toLowerCase();
  if (!host || !path) return "";
  return `${host}/${path}`;
}

export type MrUrl = { host: string; repo: string; number: string; kind: "pr" | "mr"; platform: Platform };

export function parseMrUrl(url: string): MrUrl | null {
  const m = url.match(/^https?:\/\/([^/]+)\/(.+?)\/(?:-\/)?(pull|merge_requests)\/(\d+)(?:[/?#].*)?$/i);
  if (!m) return null;
  const host = m[1].replace(/^.*@/, "").replace(/:\d*$/, "").toLowerCase();
  const pr = m[3].toLowerCase() === "pull";
  return {
    host,
    repo: m[2].replace(/\/+$/, "").toLowerCase(),
    number: m[4],
    kind: pr ? "pr" : "mr",
    platform: pr ? "github" : "gitlab",
  };
}

export type Fields = {
  number: string;
  state: "open" | "merged" | "closed";
  draft: "yes" | "no";
  head_sha: string;
  base_sha: string;
  /** GitHub's baseRefOid: the target tip, frozen at merge time for a merged PR. */
  base_ref_sha: string;
  target_branch: string;
  source_branch: string;
  web_url: string;
  title: string;
  cross_repo: "yes" | "no";
};

export function fields(platform: Platform, mr: Json): Fields {
  const o = obj(mr);
  if (platform === "github") {
    const state = str(o.state).toUpperCase();
    return {
      number: str(o.number),
      state: state === "MERGED" ? "merged" : state === "CLOSED" ? "closed" : "open",
      draft: o.isDraft === true ? "yes" : "no",
      head_sha: str(o.headRefOid),
      // GitHub diffs a PR against the merge base, which prepare.sh computes.
      base_sha: "",
      base_ref_sha: str(o.baseRefOid),
      target_branch: str(o.baseRefName),
      source_branch: str(o.headRefName),
      web_url: str(o.url),
      title: oneLine(str(o.title)),
      cross_repo: o.isCrossRepository === true ? "yes" : "no",
    };
  }
  const refs = obj(o.diff_refs);
  const state = str(o.state);
  return {
    number: str(o.iid),
    state: state === "merged" ? "merged" : state === "closed" ? "closed" : "open",
    draft: o.draft === true || o.work_in_progress === true ? "yes" : "no",
    head_sha: str(refs.head_sha) || str(o.sha),
    base_sha: str(refs.base_sha),
    base_ref_sha: "",
    target_branch: str(o.target_branch),
    source_branch: str(o.source_branch),
    web_url: str(o.web_url),
    title: oneLine(str(o.title)),
    cross_repo:
      o.source_project_id !== undefined && o.source_project_id !== o.target_project_id ? "yes" : "no",
  };
}

/** The first paragraph, without markdown markers; list items join with " · ". */
export const summarize = (body: string) => {
  const lines = (body.trim().split(/\n\s*\n/)[0] ?? "")
    .split("\n")
    .map((l) => l.replace(/^\s*(#{1,6}\s+|[-*+]\s+|\d+[.)]\s+|>\s*)/, "").replace(/\*\*|__/g, "").trim())
    .filter(Boolean);
  const first = oneLine(lines.join(" · "));
  return first.length > 140 ? `${first.slice(0, 137)}...` : first;
};

/** A readable author: GitLab's display name, unless it's masked, else the username. */
export const authorName = (name: string, username: string) => {
  if (name && !/^\**$/.test(name)) return name;
  if (/^project_\d+_bot/.test(username)) return "project bot";
  return username || "ghost";
};
const capBody = (body: string) => (body.length > 2000 ? `${body.slice(0, 2000)}...` : body);

export class UnreadableThreads extends Error {}

/**
 * Normalizes review threads. Throws UnreadableThreads when the response is an
 * error instead of a discussion list. `truncated` is true when GitHub has more
 * than the query asked for.
 */
export function threads(platform: Platform, raw: Json, webUrl: string): { list: Thread[]; truncated: boolean } {
  const out: Thread[] = [];
  if (platform === "github") {
    const pullRequest = obj(obj(obj(raw).data).repository).pullRequest;
    if (pullRequest === undefined || pullRequest === null || Array.isArray(pullRequest) || typeof pullRequest !== "object")
      throw new UnreadableThreads("the GraphQL response has no pullRequest");
    const pr = obj(pullRequest);
    const more = (v: Json | undefined) => obj(obj(v).pageInfo).hasNextPage === true;
    let truncated = more(pr.reviewThreads) || more(pr.comments) || more(pr.reviews);
    for (const t of arr(obj(pr.reviewThreads).nodes)) {
      const th = obj(t);
      if (more(th.comments)) truncated = true;
      const first = obj(arr(obj(th.comments).nodes)[0]);
      const body = str(first.body);
      out.push({
        id: str(th.id),
        author: str(obj(first.author).login) || "ghost",
        resolvable: true,
        resolved: th.isResolved === true,
        summary: summarize(body),
        body: capBody(body),
        url: str(first.url),
        path: str(th.path),
        line: typeof th.line === "number" ? th.line : null,
      });
    }
    for (const kind of ["comments", "reviews"]) {
      for (const c of arr(obj(pr[kind]).nodes)) {
        const co = obj(c);
        const body = str(co.body);
        if (!body.trim()) continue;
        out.push({
          id: str(co.id),
          author: str(obj(co.author).login) || "ghost",
          resolvable: false,
          resolved: false,
          summary: summarize(body),
          body: capBody(body),
          url: str(co.url),
          path: "",
          line: null,
        });
      }
    }
    return { list: out, truncated };
  }
  const discussions = Array.isArray(raw) ? raw.flatMap((v) => (Array.isArray(v) ? v : [v])) : [raw];
  for (const d of discussions)
    if (!Array.isArray(obj(d).notes)) throw new UnreadableThreads("a discussion page is not a list of discussions");
  for (const d of discussions) {
    const notes = arr(obj(d).notes).map(obj).filter((n) => n.system !== true);
    if (notes.length === 0) continue;
    const first = notes[0];
    const resolvable = notes.some((n) => n.resolvable === true);
    const position = obj(first.position);
    const body = str(first.body);
    out.push({
      id: str(obj(d).id),
      author: authorName(str(obj(first.author).name), str(obj(first.author).username)),
      resolvable,
      resolved: resolvable && notes.every((n) => n.resolvable !== true || n.resolved === true),
      summary: summarize(body),
      body: capBody(body),
      url: webUrl ? `${webUrl}#note_${str(first.id)}` : "",
      path: str(position.new_path) || str(position.old_path),
      line: typeof position.new_line === "number" ? position.new_line : null,
    });
  }
  return { list: out, truncated: false };
}

export function openNumbers(platform: Platform, list: Json[]): string[] {
  return list.map((v) => str(obj(v)[platform === "github" ? "number" : "iid"])).filter(Boolean);
}

export function get(value: Json, path: string): string {
  let cur: Json | undefined = value;
  for (const key of path.split(".").filter(Boolean)) {
    if (Array.isArray(cur) && /^\d+$/.test(key)) cur = cur[Number(key)];
    else cur = obj(cur)[key];
    if (cur === undefined) return "";
  }
  if (cur === null || cur === undefined) return "";
  return typeof cur === "object" ? JSON.stringify(cur) : String(cur);
}

const kv = (rec: Record<string, string>) =>
  Object.entries(rec)
    .map(([k, v]) => `${k}=${oneLine(v)}`)
    .join("\n") + "\n";

const asPlatform = (p: string | undefined): Platform =>
  p === "github" || p === "gitlab" ? p : fail(`platform must be github or gitlab, got ${p}`);

function main(argv: string[]) {
  const [cmd, ...rest] = argv;
  switch (cmd) {
    case "run-id":
      process.stdout.write(`${randomUUID()}\n`);
      return;
    case "process-ended": {
      try {
        process.kill(Number(rest[0]), 0);
      } catch (error) {
        if ((error as NodeJS.ErrnoException).code === "ESRCH") {
          process.stdout.write("yes\n");
          return;
        }
      }
      process.stdout.write("no\n");
      return;
    }
    case "older-than": {
      const [time = "", minutes] = rest;
      const stamp = new Date(time);
      // Only expire timestamps in the format written by now_utc. JS also parses "1" as a date.
      const expired = Date.now() - stamp.getTime() > Number(minutes) * 60_000 &&
        stamp.toISOString().replace(".000Z", "Z") === time;
      process.stdout.write(expired ? "yes\n" : "no\n");
      return;
    }
    case "url": {
      const u = parseMrUrl(rest[0] ?? "");
      if (!u) fail(`not a GitHub PR or GitLab MR URL: ${rest[0] ?? ""}`);
      process.stdout.write(kv(u as MrUrl));
      return;
    }
    case "remote-key":
      process.stdout.write(`${remoteKey(rest[0] ?? "")}\n`);
      return;
    case "fields":
      process.stdout.write(kv(fields(asPlatform(rest[0]), readJson(rest[1] ?? fail("missing mr.json")))));
      return;
    case "threads": {
      const [p, file, webUrl, out] = rest;
      if (!file || !out) fail("usage: threads <platform> <raw.json> <web-url> <out.json>");
      const raw = asPlatform(p) === "gitlab" ? pages(file as string) : readJson(file as string);
      let result: { list: Thread[]; truncated: boolean };
      try {
        result = threads(p as Platform, raw, webUrl ?? "");
      } catch (err) {
        return fail(`unreadable threads: ${(err as Error).message}`);
      }
      fs.writeFileSync(out as string, `${JSON.stringify(result.list, null, 2)}\n`);
      const open = result.list.filter((t) => t.resolvable && !t.resolved).length;
      process.stdout.write(
        `threads=${result.list.length}\nopen_threads=${open}\nthreads_truncated=${result.truncated ? "yes" : "no"}\n`,
      );
      return;
    }
    case "open-numbers":
      for (const n of openNumbers(asPlatform(rest[0]), pages(rest[1] ?? fail("missing list.json"))))
        process.stdout.write(`${n}\n`);
      return;
    case "get":
      process.stdout.write(`${get(readJson(rest[0] ?? fail("missing file")), rest[1] ?? "")}\n`);
      return;
    case "rename":
      if (!rest[0] || !rest[1]) fail("usage: rename <from> <to>");
      fs.renameSync(rest[0] as string, rest[1] as string);
      return;
    default:
      fail(`unknown command: ${cmd ?? ""} (see the header of platform.ts)`);
  }
}

if (import.meta.main ?? process.argv[1]?.endsWith("platform.ts")) main(process.argv.slice(2));

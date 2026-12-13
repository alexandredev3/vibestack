#!/usr/bin/env node
// Keeps the per-agent packaging in step with the skills. Run it after you add or rename a
// skill, hide or show one, or bump the version. With --check it writes nothing, reports what
// is out of step, and exits 1.

import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const { parse: parseYaml } = await import("yaml").catch((error) => {
  if (error.code !== "ERR_MODULE_NOT_FOUND") throw error;
  console.error("Missing YAML parser. Run `npm ci --prefix scripts` from the repository root.");
  process.exit(1);
});

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const SKILLS = join(ROOT, "skills");
const AGENTS = join(ROOT, "agents");
const CHECK = process.argv.includes("--check");

// Claude Code's manifest is the source. The others copy these fields from it.
const SOURCE = ".claude-plugin/plugin.json";
const MARKETPLACE = ".claude-plugin/marketplace.json";
const MANIFESTS = [".codex-plugin/plugin.json", ".cursor-plugin/plugin.json", ".antigravity-plugin/plugin.json"];
const SHARED = ["name", "version", "description"];

// Claude Code, Cursor and Antigravity hide a skill from the model with
// `disable-model-invocation: true`. Codex ignores that key and reads this file instead.
const OPENAI_YAML = "policy:\n  allow_implicit_invocation: false\n";

// Cursor and Antigravity load a skill only when its `name` matches its folder.
const SKILL_NAME = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const ANTIGRAVITY_BODY_LIMIT = 24_000;

// Only Claude Code fills in ${CLAUDE_SKILL_DIR}, and each agent invokes skills its own way.
// The frontmatter may still use the variable, as in a Claude Code `allowed-tools` rule.
const TEXT_RULES = [
  { re: /CLAUDE_SKILL_DIR/, frontmatter: false, fix: "write the path relative to the skill's folder, such as `../<name>/SKILL.md` or `scripts/x.sh`" },
  { re: /\/vibestack:(?!<name>)[a-z]/, frontmatter: true, fix: "name the skill in bold, such as **why**, since each agent invokes skills its own way" },
];

const problems = [];
const changes = new Map();
const rel = (path) => relative(ROOT, path);
const isMapping = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

function parseObject(path, text, parse) {
  try {
    const data = parse(text);
    if (!isMapping(data)) throw new Error("expected a mapping");
    return data;
  } catch (error) {
    problems.push(`${rel(path)}: ${error.message}`);
  }
}

function remove(path) {
  rmSync(path);
  const dir = dirname(path);
  if (readdirSync(dir).length === 0) rmSync(dir, { recursive: true });
}

function walk(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (entry.name === "node_modules") return [];
    return entry.isDirectory() ? walk(path) : [path];
  });
}

function splitFrontmatter(text) {
  const match = text.match(/^\uFEFF?---[ \t]*\r?\n([\s\S]*?)\r?\n---[ \t]*(?:\r?\n|$)/);
  if (!match) return { frontmatter: "", body: text, offset: 0 };
  return { frontmatter: match[1], body: text.slice(match[0].length), offset: match[0].split("\n").length - 1 };
}

function syncManifest(manifest, source) {
  const path = join(ROOT, manifest);
  if (!existsSync(path)) {
    problems.push(`${manifest} is missing`);
    return;
  }
  const text = readFileSync(path, "utf8");
  const data = parseObject(path, text, JSON.parse);
  if (!data) return;

  let target = data;
  let keys = SHARED;
  if (manifest === MARKETPLACE) {
    const roots = Array.isArray(data.plugins) ? data.plugins.filter((plugin) => plugin?.source === "./") : [];
    if (roots.length !== 1) {
      problems.push(`${manifest} must have exactly one plugin with source "./"`);
      return;
    }
    target = roots[0];
    keys = ["name"];
  }
  if (keys.every((key) => target[key] === source[key])) return;
  for (const key of keys) target[key] = source[key];
  const newline = text.includes("\r\n") ? "\r\n" : "\n";
  const next = JSON.stringify(data, null, 2).replaceAll("\n", newline);
  changes.set(path, text.endsWith("\n") ? next + newline : next);
}

function syncSkill(path, skill, { frontmatter, body }) {
  const bytes = Buffer.byteLength(body.trim());
  if (bytes > ANTIGRAVITY_BODY_LIMIT) {
    problems.push(`${rel(path)} body is ${bytes} bytes. Antigravity loads only ${ANTIGRAVITY_BODY_LIMIT}. Move details into references.`);
  }
  if (!frontmatter) {
    problems.push(`${rel(path)} needs YAML frontmatter between --- lines`);
    return;
  }
  const data = parseObject(path, frontmatter, parseYaml);
  if (!data) return;
  if (data.name !== skill) problems.push(`${rel(path)} must use its folder name "${skill}" as its name`);
  const hidden = data["disable-model-invocation"];
  if (hidden !== undefined && typeof hidden !== "boolean") {
    problems.push(`${rel(path)} must set disable-model-invocation to a boolean`);
    return;
  }

  const yaml = join(dirname(path), "agents", "openai.yaml");
  if (!existsSync(yaml)) {
    if (hidden) changes.set(yaml, OPENAI_YAML);
    return;
  }
  const current = readFileSync(yaml, "utf8");
  const metadata = parseObject(yaml, current, parseYaml);
  if (!metadata) return;
  if (metadata.policy !== undefined && !isMapping(metadata.policy)) {
    problems.push(`${rel(yaml)} needs a mapping for policy`);
    return;
  }
  const allow = metadata.policy?.allow_implicit_invocation;
  if (hidden && allow !== false) {
    problems.push(`${rel(yaml)} must set policy.allow_implicit_invocation to false, because the skill sets disable-model-invocation`);
  } else if (!hidden && allow === false) {
    // Remove only files generated here. Keep custom metadata and comments intact.
    if (current.replaceAll("\r\n", "\n") === OPENAI_YAML) changes.set(yaml, null);
    else problems.push(`${rel(yaml)} hides the skill from Codex, but SKILL.md doesn't set disable-model-invocation`);
  } else if (allow !== undefined && typeof allow !== "boolean") {
    problems.push(`${rel(yaml)} must set policy.allow_implicit_invocation to a boolean`);
  }
}

const sourcePath = join(ROOT, SOURCE);
const source = parseObject(sourcePath, readFileSync(sourcePath, "utf8"), JSON.parse);
if (source) {
  for (const key of SHARED) {
    if (typeof source[key] !== "string" || !source[key].trim()) problems.push(`${SOURCE} needs a nonempty ${key}`);
  }
  if (!problems.length) {
    for (const manifest of [...MANIFESTS, MARKETPLACE]) syncManifest(manifest, source);
  }
}

// Antigravity discovers agents here, independently of Claude's explicit manifest paths.
if (existsSync(AGENTS)) {
  for (const path of walk(AGENTS).filter((file) => file.endsWith(".md"))) {
    const { frontmatter } = splitFrontmatter(readFileSync(path, "utf8"));
    const tools = parseObject(path, frontmatter, parseYaml)?.tools;
    if (tools !== undefined && !(Array.isArray(tools) && tools.every((id) => typeof id === "string" && id.trim()))) {
      problems.push(`${rel(path)} must list Antigravity tools as a YAML array of names`);
    }
  }
}

for (const skill of readdirSync(SKILLS).filter((name) => existsSync(join(SKILLS, name, "SKILL.md")))) {
  const dir = join(SKILLS, skill);
  if (!SKILL_NAME.test(skill) || skill.length > 64) problems.push(`skills/${skill} is not lowercase words joined by hyphens, at most 64 characters`);
  for (const path of walk(dir).filter((file) => file.endsWith(".md"))) {
    const text = readFileSync(path, "utf8");
    const parsed = splitFrontmatter(text);
    if (path === join(dir, "SKILL.md")) syncSkill(path, skill, parsed);
    text.split("\n").forEach((line, index) => {
      for (const rule of TEXT_RULES) {
        if ((rule.frontmatter || index >= parsed.offset) && rule.re.test(line)) problems.push(`${rel(path)}:${index + 1}: ${rule.fix}`);
      }
    });
  }
}

// Validate the entire package before applying any edits, particularly policy removals.
const apply = !CHECK && problems.length === 0;
for (const [path, content] of changes) {
  if (apply) {
    if (content === null) remove(path);
    else {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, content);
    }
  }
  console.log(`${apply ? "wrote" : "STALE"} ${rel(path)}${content === null ? " (removed)" : ""}`);
}
for (const problem of problems) console.log(`FAIL ${problem}`);
if (problems.length > 0 || (CHECK && changes.size > 0)) process.exit(1);

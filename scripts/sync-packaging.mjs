#!/usr/bin/env node
// Keeps the per-agent packaging in step with the skills. Run it after you add or rename a
// skill, hide or show one, or bump the version. With --check it writes nothing, reports what
// is out of step, and exits 1.

import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const SKILLS = join(ROOT, "skills");
const CHECK = process.argv.includes("--check");

// Claude Code's manifest is the source. The others copy these fields from it.
const SOURCE = ".claude-plugin/plugin.json";
const MANIFESTS = [".codex-plugin/plugin.json", ".cursor-plugin/plugin.json", ".antigravity-plugin/plugin.json"];
const SHARED = ["name", "version", "description"];

// Claude Code, Cursor and Antigravity hide a skill from the model with
// `disable-model-invocation: true`. Codex ignores that key and reads this file instead.
const OPENAI_YAML = "policy:\n  allow_implicit_invocation: false\n";
const HIDDEN = /^disable-model-invocation:\s*true\s*$/m;

// Cursor and Antigravity load a skill only when its `name` matches its folder.
const SKILL_NAME = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

// Only Claude Code fills in ${CLAUDE_SKILL_DIR}, and each agent invokes skills its own way.
// The frontmatter may still use the variable, as in a Claude Code `allowed-tools` rule.
const TEXT_RULES = [
  { re: /CLAUDE_SKILL_DIR/, frontmatter: false, fix: "write the path relative to the skill's folder, such as `../<name>/SKILL.md` or `scripts/x.sh`" },
  { re: /\/vibestack:(?!<name>)[a-z]/, frontmatter: true, fix: "name the skill in bold, such as **why**, since each agent invokes skills its own way" },
];

const problems = [];
const writes = [];
const rel = (path) => relative(ROOT, path);

function write(path, text) {
  writes.push(rel(path));
  if (CHECK) return;
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, text);
}

function remove(path) {
  writes.push(`${rel(path)} (removed)`);
  if (CHECK) return;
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
  const match = text.match(/^---\n([\s\S]*?)\n---\n?/);
  if (!match) return { frontmatter: "", body: text, offset: 0 };
  return { frontmatter: match[1], body: text.slice(match[0].length), offset: match[0].split("\n").length - 1 };
}

const source = JSON.parse(readFileSync(join(ROOT, SOURCE), "utf8"));
for (const manifest of MANIFESTS) {
  const path = join(ROOT, manifest);
  if (!existsSync(path)) {
    problems.push(`${manifest} is missing`);
    continue;
  }
  const data = JSON.parse(readFileSync(path, "utf8"));
  const stale = SHARED.filter((key) => data[key] !== source[key]);
  if (stale.length === 0) continue;
  for (const key of stale) data[key] = source[key];
  write(path, `${JSON.stringify(data, null, 2)}\n`);
}

for (const skill of readdirSync(SKILLS).filter((name) => existsSync(join(SKILLS, name, "SKILL.md")))) {
  const dir = join(SKILLS, skill);
  const { frontmatter } = splitFrontmatter(readFileSync(join(dir, "SKILL.md"), "utf8"));
  const name = frontmatter.match(/^name:(.*)$/m)?.[1].trim().replace(/^(["'])(.*)\1$/, "$2");
  if (name !== skill) problems.push(`skills/${skill}/SKILL.md has name ${JSON.stringify(name ?? "")}, not its folder name`);
  if (!SKILL_NAME.test(skill) || skill.length > 64) problems.push(`skills/${skill} is not lowercase words joined by hyphens, at most 64 characters`);

  const yaml = join(dir, "agents", "openai.yaml");
  const current = existsSync(yaml) ? readFileSync(yaml, "utf8") : undefined;
  if (HIDDEN.test(frontmatter)) {
    if (current === undefined) write(yaml, OPENAI_YAML);
    else if (!/^\s*allow_implicit_invocation:\s*false\s*$/m.test(current)) {
      problems.push(`${rel(yaml)} must set policy.allow_implicit_invocation to false, because the skill sets disable-model-invocation`);
    }
  } else if (current === OPENAI_YAML) remove(yaml);
  else if (current !== undefined && /allow_implicit_invocation:\s*false/.test(current)) {
    problems.push(`${rel(yaml)} hides the skill from Codex, but SKILL.md doesn't set disable-model-invocation`);
  }

  for (const path of walk(dir).filter((file) => file.endsWith(".md"))) {
    const text = readFileSync(path, "utf8");
    const { offset } = splitFrontmatter(text);
    text.split("\n").forEach((line, index) => {
      for (const rule of TEXT_RULES) {
        if ((rule.frontmatter || index >= offset) && rule.re.test(line)) problems.push(`${rel(path)}:${index + 1}: ${rule.fix}`);
      }
    });
  }
}

for (const path of writes) console.log(`${CHECK ? "STALE" : "wrote"} ${path}`);
for (const problem of problems) console.log(`FAIL ${problem}`);
if (problems.length > 0 || (CHECK && writes.length > 0)) process.exit(1);

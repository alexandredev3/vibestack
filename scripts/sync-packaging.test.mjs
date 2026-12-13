import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const script = "sync-packaging.mjs";
const manifests = [".codex-plugin/plugin.json", ".cursor-plugin/plugin.json", ".antigravity-plugin/plugin.json"];
const marketplace = ".claude-plugin/marketplace.json";
const source = ".claude-plugin/plugin.json";
const skill = "skills/demo/SKILL.md";
const policy = "skills/demo/agents/openai.yaml";
const generated = "policy:\n  allow_implicit_invocation: false\n";

// Exercise the CLI on a disposable plugin beneath this package so it resolves the same dependencies.
function fixture(t) {
  const here = dirname(fileURLToPath(import.meta.url));
  const root = mkdtempSync(join(here, ".sync-test-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const entry = join(root, "scripts", script);
  mkdirSync(dirname(entry));
  copyFileSync(join(here, script), entry);
  function put(file, content) {
    const path = join(root, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, typeof content === "string" ? content : JSON.stringify(content, null, 2));
  }
  function read(file) {
    const path = join(root, file);
    return existsSync(path) ? readFileSync(path, "utf8") : undefined;
  }
  function run(expectedStatus, ...args) {
    const result = spawnSync(process.execPath, [entry, ...args], { encoding: "utf8" });
    assert.equal(result.status, expectedStatus, result.stdout + result.stderr);
    return result.stdout;
  }
  for (const path of [source, ...manifests]) put(path, { name: "example", version: "1", description: "Example" });
  put(marketplace, { name: "catalog", plugins: [{ name: "other", source: "./other" }, { name: "example", source: "./" }] });
  put(skill, "---\nname: demo\n---\n");
  return { put, read, run };
}

test("a commented invocation flag and CRLF frontmatter keep the Codex policy", (t) => {
  const { put, read, run } = fixture(t);
  put(skill, "---\r\nname: 'demo' # label\r\ndisable-model-invocation: true # manual only\r\n---\r\n");
  run(1, "--check");
  assert.equal(read(policy), undefined);
  run(0);
  assert.equal(read(policy), generated);
  run(0, "--check");
  put(skill, "---\nname: demo\ndisable-model-invocation: true # manual only\n---\n");
  run(0);
  assert.equal(read(policy), generated);
});

test("Antigravity's limit counts UTF-8 bytes in the trimmed skill body only", (t) => {
  const { put, run } = fixture(t);
  const full = "---\nname: demo\ndescription: Test\n---\n\n  " + "é".repeat(12_000);
  put(skill, full + "  \n");
  run(0, "--check");
  put(skill, full + "x\n");
  assert.match(run(1, "--check"), /24001 bytes/);
});

test("showing a skill only removes the generated policy, including CRLF copies", (t) => {
  const { put, read, run } = fixture(t);
  const crlf = generated.replaceAll("\n", "\r\n");
  put(policy, crlf);
  run(1, "--check");
  assert.equal(read(policy), crlf);
  run(0);
  assert.equal(read(policy), undefined);
  const custom = "interface:\n  display_name: Demo\n" + generated;
  put(policy, custom);
  run(1);
  assert.equal(read(policy), custom);
});

test("only a boolean nested under policy disables implicit invocation", (t) => {
  const { put, read, run } = fixture(t);
  put(skill, "---\nname: demo\ndisable-model-invocation: true\n---\n");
  for (const text of [
    "allow_implicit_invocation: false\n",
    "interface:\n  allow_implicit_invocation: false\n",
    "policy:\n  allow_implicit_invocation: 'false'\n",
    "policy: [\n",
  ]) {
    put(policy, text);
    assert.match(run(1, "--check"), /openai\.yaml/);
    assert.equal(read(policy), text);
  }
  put(policy, "policy: { allow_implicit_invocation: false } # explicit only\n");
  run(0, "--check");
});

test("invalid frontmatter leaves policies and pending manifest edits untouched", (t) => {
  const { put, read, run } = fixture(t);
  put(source, { name: "changed", version: "2", description: "Changed" });
  const oldManifest = read(manifests[0]);
  put(policy, generated);
  for (const text of [
    "---\nname: demo\n",
    "---\nname: demo\ndescription: [\n---\n",
    "---\nname: demo\ndisable-model-invocation: 'true'\n---\n",
  ]) {
    put(skill, text);
    assert.match(run(1), /SKILL\.md/);
    assert.equal(read(policy), generated);
    assert.equal(read(manifests[0]), oldManifest);
  }
});

test("malformed policy data on another skill blocks a scheduled policy removal", (t) => {
  const { put, read, run } = fixture(t);
  put(policy, generated);
  put("skills/extra/SKILL.md", "---\nname: extra\n---\n");
  for (const text of ["policy: invalid\n", "policy:\n  allow_implicit_invocation: 'false'\n"]) {
    put("skills/extra/agents/openai.yaml", text);
    assert.match(run(1), /openai\.yaml/);
    assert.equal(read(policy), generated);
  }
});

test("Antigravity agent tools must be a list, even when Claude has its own entry", (t) => {
  const { put, run } = fixture(t);
  const agent = "agents/reviewer.md";
  const entry = (tools) => `---\nname: reviewer\ndescription: Review edits\ntools: ${tools}\n---\n`;
  put(".claude-plugin/agents/reviewer.md", entry("Read, Edit"));
  put(agent, entry("Read, Edit"));
  assert.match(run(1, "--check"), /reviewer\.md.*tools/);
  put(agent, entry("[read_file, edit_file]"));
  run(0, "--check");
});

test("a rename updates only the root marketplace entry and the other manifests", (t) => {
  const { put, read, run } = fixture(t);
  const original = read(marketplace);
  put(source, { name: "renamed", version: "1", description: "Example" });
  assert.match(run(1, "--check"), /marketplace\.json/);
  assert.equal(read(marketplace), original);
  run(0);
  assert.equal(read(marketplace), original.replace('"example"', '"renamed"'));
  for (const path of manifests) assert.equal(JSON.parse(read(path)).name, "renamed");
  run(0, "--check");
});

test("a stale marketplace entry alone fails check, and missing or ambiguous entries block writes", (t) => {
  const { put, read, run } = fixture(t);
  put(marketplace, { name: "catalog", plugins: [{ source: "./", name: "old" }] });
  run(1, "--check");
  run(0);
  assert.equal(JSON.parse(read(marketplace)).plugins[0].name, "example");
  put(policy, generated);
  for (const plugins of [[], [{ source: "./", name: "a" }, { source: "./", name: "b" }]]) {
    put(marketplace, { name: "catalog", plugins });
    assert.match(run(1), /marketplace\.json/);
    assert.equal(read(policy), generated);
  }
});

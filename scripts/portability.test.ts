import { expect, test } from "bun:test";
import { execFileSync } from "node:child_process";
import { accessSync, constants, existsSync, mkdtempSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve, sep } from "node:path";

const root = resolve(import.meta.dir, "..");
const read = (file: string) => readFileSync(join(root, file), "utf8");
const skills = [...new Bun.Glob("skills/*/SKILL.md").scanSync(root)];

function parseMarkdown(file: string) {
  const parts = read(file).match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n([\s\S]*)$/);
  if (!parts) throw new Error(`Missing frontmatter in ${file}`);
  const meta = Bun.YAML.parse(parts[1]) as {
    name: string;
    description: string;
    "disable-model-invocation"?: boolean;
  };
  return { meta, body: parts[2] };
}

test("both manifests describe the same release and ship the worker instructions", () => {
  const plugin = JSON.parse(read("plugin.json"));
  const claude = JSON.parse(read(".claude-plugin/plugin.json"));
  const marketplace = JSON.parse(read(".claude-plugin/marketplace.json"));
  expect(plugin.$schema).toBe("https://agent-plugins.org/schemas/1.0.0/plugin.schema.json");
  for (const key of ["name", "version", "description"]) {
    expect(plugin[key]).toBeTruthy();
    expect(claude[key]).toBe(plugin[key]);
  }
  expect(marketplace.plugins).toContainEqual(expect.objectContaining({ name: plugin.name, source: "./" }));
  const roles = claude.agents.map((file: string) => parseMarkdown(file).meta.name);
  expect(roles.sort()).toEqual(["comment-sicko", "playbook-agent"]);
});

test("the shell can launch skill tools from a fresh checkout", () => {
  for (const path of [
    "playbook/scripts/watch-pr/watch-pr",
    "statechart/scripts/statechart",
    "statechart/scripts/test/checker.ts",
    "pr-brief/scripts/prepare.sh",
    "pr-brief/scripts/lock.sh",
    "pr-brief/scripts/save.sh",
    "pr-brief/scripts/node-ts",
    "big-bang-merge/scripts/detect-platform.sh",
    "big-bang-merge/scripts/naming-samples.sh",
    "big-bang-merge/scripts/open-stack.sh",
  ]) accessSync(join(root, "skills", path), constants.X_OK);
});

test("the worktree audit separates missing checkouts from tracked edits", () => {
  const cwd = realpathSync(mkdtempSync(join(tmpdir(), "audit-")));
  const env = { ...process.env, PATH: `${cwd}:${process.env.PATH}`, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  const git = (...args: string[]) => execFileSync("git", args, { cwd, env });
  try {
    for (const cli of ["origin", "gh"]) writeFileSync(join(cwd, cli), "#!/bin/sh\nexit 1\n", { mode: 0o755 });
    git("init", "-q", "-b", "main", "repo");
    writeFileSync(join(cwd, "repo/file"), "original");
    git("-C", "repo", "add", "file");
    git("-C", "repo", "-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "-qm", "initial");
    for (const name of ["gone", "has edits"]) git("-C", "repo", "worktree", "add", "-q", "--detach", `../${name}`);
    renameSync(join(cwd, "gone"), join(cwd, "moved"));
    writeFileSync(join(cwd, "has edits/file"), "changed");
    const script = join(root, "skills/playbook/scripts/worktree-audit.sh");
    const audit = execFileSync("bash", [script, "-b", "main", "repo"], { cwd, env, encoding: "utf8" });
    expect(audit).toContain(`\tmissing\t?\t-\thold-unknown\t${cwd}/gone\n`);
    expect(audit).toContain(`\twip:1\tdetached\t-\thold-wip\t${cwd}/has edits\n`);
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});

test("every skill has matching discovery and invocation settings", () => {
  expect(skills.length).toBeGreaterThan(0);
  for (const file of skills) {
    const { meta, body } = parseMarkdown(file);
    expect(meta.name, file).toBe(basename(dirname(file)));
    expect(meta.description?.trim(), file).toBeTruthy();
    // Antigravity reads only the first 24,000 bytes of the body.
    expect(Buffer.byteLength(body.trim()), file).toBeLessThanOrEqual(24_000);
    const policy = join(dirname(file), "agents/openai.yaml");
    const codex = (existsSync(join(root, policy)) ? Bun.YAML.parse(read(policy)) : {}) as {
      policy?: { allow_implicit_invocation?: boolean };
    };
    const manual = meta["disable-model-invocation"] ?? false;
    expect(typeof manual, file).toBe("boolean");
    expect(codex.policy?.allow_implicit_invocation ?? true, file).toBe(!manual);
    expect(body, file).not.toMatch(/CLAUDE_SKILL_DIR|\/vibestack:[a-z]|subagent_type:|AskUserQuestion/);
  }
});

test("skill and reference links resolve inside the plugin", () => {
  for (const file of new Bun.Glob("skills/**/*.md").scanSync(root)) {
    if (file.split(sep).includes("node_modules")) continue;
    for (const [, link] of read(file).matchAll(/\]\(((?:\.\.?\/|references\/|playbooks\/)[^#)\s]+\.md)/g)) {
      const target = resolve(root, dirname(file), link);
      expect(target.startsWith(root + sep) && existsSync(target), `${file} → ${link}`).toBe(true);
    }
  }
});

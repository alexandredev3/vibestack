import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

const scripts = path.resolve(import.meta.dirname, "..");
const model = path.resolve(scripts, "../../pr-brief/references/model");

test("statechart uses the pinned TypeScript checker even with a Java reference configured", (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-backend-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const out = path.join(dir, "result");
  const r = spawnSync(
    process.execPath,
    [
      path.join(scripts, "statechart.ts"),
      path.join(model, "One.tla"),
      "--view",
      path.join(model, "viewOne.mjs"),
      "--out",
      out,
    ],
    {
      cwd: dir,
      encoding: "utf8",
      env: { ...process.env, JAVA: path.join(dir, "missing-java"), TLA2TOOLS: "missing.jar" },
    },
  );
  assert.equal(r.status, 0, r.stderr);
  assert.match(fs.readFileSync(path.join(out, "tlc.out"), "utf8"), /rev: tla-ts/);
  assert.equal(
    fs.readFileSync(path.join(out, "chart.mmd"), "utf8"),
    fs.readFileSync(path.join(model, "chart.mmd"), "utf8"),
  );
});

test("a fresh plugin installs the checker outside the plugin and can rerun without npm", (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-install-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const plugin = path.join(dir, "plugin copy");
  fs.cpSync(scripts, plugin, {
    recursive: true,
    filter: (file) => !["node_modules", "test"].includes(path.basename(file)),
  });
  const spec = path.join(scripts, "test/corpus/Counter/Counter.tla");
  const run = (out: string, env: NodeJS.ProcessEnv) =>
    spawnSync(process.execPath, [path.join(plugin, "statechart.ts"), spec, "--out", out], {
      cwd: dir,
      encoding: "utf8",
      env: { ...process.env, XDG_CACHE_HOME: path.join(dir, ".cache"), ...env },
    });

  const missing = run("no-npm", { PATH: "" });
  assert.equal(missing.status, 2);
  assert.match(missing.stderr, /Cannot install tla@.*npm/);
  assert.equal(fs.existsSync(path.join(dir, "no-npm")), false);

  // A file where the cache folder belongs blocks the write for every user, root included.
  const blocked = path.join(dir, "blocked");
  fs.writeFileSync(blocked, "");
  const unwritable = run("unwritable", { XDG_CACHE_HOME: blocked });
  assert.equal(unwritable.status, 2);
  assert.match(unwritable.stderr, /Cannot install tla@.* Cannot write to the cache folder .*blocked/);
  assert.doesNotMatch(unwritable.stderr, /Check that npm/);

  const first = run("first", {});
  assert.equal(first.status, 0, first.stderr);
  assert.equal(fs.existsSync(path.join(plugin, "node_modules")), false);
  const cached = run("cached", { HOME: dir, XDG_CACHE_HOME: "relative", PATH: "" });
  assert.equal(cached.status, 0, cached.stderr);
  assert.equal(
    fs.readFileSync(path.join(dir, "cached/chart.mmd"), "utf8"),
    fs.readFileSync(path.join(path.dirname(spec), "chart.mmd"), "utf8"),
  );
});

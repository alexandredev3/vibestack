import { exec } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";

// Newer TLC versions include arguments in action labels, changing existing views.
export const TLC_VERSION_FLAG = "-Dtla-ts.tlc=1.7.4";

const scripts = import.meta.dirname;
const install = promisify(exec);
const cli = (dir: string) => path.join(dir, "node_modules/tla/dist/cli.js");

function installed(dir: string, version: string) {
  if (!fs.existsSync(cli(dir))) return false;
  try {
    const info = fs.readFileSync(path.join(dir, "node_modules/tla/package.json"), "utf8");
    return JSON.parse(info).version === version;
  } catch {
    return false;
  }
}

// Only publish a complete install. The worker's temporary directory is cleaned
// on cancellation, but it can be on a different filesystem from the cache.
function publish(stage: string, target: string) {
  try {
    fs.renameSync(stage, target);
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== "EXDEV") throw error;
    const copy = fs.mkdtempSync(`${target}-`);
    try {
      fs.cpSync(stage, copy, { recursive: true, verbatimSymlinks: true });
      fs.renameSync(copy, target);
    } finally {
      fs.rmSync(copy, { recursive: true, force: true });
    }
  }
}

export async function tlaCli(): Promise<string> {
  const manifest = fs.readFileSync(path.join(scripts, "package.json"), "utf8");
  const version: string = JSON.parse(manifest).dependencies.tla;
  if (installed(scripts, version)) return cli(scripts);

  // Plugin directories can be read-only. Never install into the caller's project.
  const lock = fs.readFileSync(path.join(scripts, "package-lock.json"));
  const key = createHash("sha256").update(lock).digest("hex");
  const xdg = process.env.XDG_CACHE_HOME;
  const cache = xdg && path.isAbsolute(xdg) ? xdg : path.join(os.homedir(), ".cache");
  const target = path.join(cache, "vibestack", "statechart", key);
  if (installed(target, version)) return cli(target);

  const stage = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-install-"));
  let downloaded = false;
  try {
    fs.writeFileSync(path.join(stage, "package.json"), manifest);
    fs.writeFileSync(path.join(stage, "package-lock.json"), lock);
    await install("npm ci --omit=dev --ignore-scripts --no-audit --no-fund", {
      cwd: stage,
      windowsHide: true,
    });
    if (!installed(stage, version)) throw new Error("npm did not install the expected CLI.");
    downloaded = true;
    fs.mkdirSync(path.dirname(target), { recursive: true });
    publish(stage, target);
  } catch (error) {
    // Another worker may have finished installing the same lockfile first.
    if (installed(target, version)) return cli(target);
    const hint = !downloaded
      ? `Check that npm is available and can reach its registry, or run npm ci in ${scripts}.`
      : fs.existsSync(target)
        ? `Clear the incomplete cache at ${target} and retry.`
        : `Cannot write to the cache folder ${path.dirname(target)}. Make it writable, set XDG_CACHE_HOME to a writable folder, or run npm ci in ${scripts}.`;
    throw new Error(
      `Cannot install tla@${version}. ${hint}\n${error instanceof Error ? error.message : error}`,
    );
  } finally {
    fs.rmSync(stage, { recursive: true, force: true });
  }
  return cli(target);
}

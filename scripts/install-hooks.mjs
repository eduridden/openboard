#!/usr/bin/env node
// Installs the pre-commit and pre-merge-commit hooks. Runs automatically on `npm install`.
// Hooks live in the common git dir, which git reports for the main checkout and
// for a linked worktree alike (in a worktree `.git` is a file, not a folder).
import { mkdirSync, writeFileSync, chmodSync } from "node:fs";
import { join, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const r = spawnSync("git", ["rev-parse", "--git-common-dir"], { encoding: "utf8" });
if (r.status !== 0 || !r.stdout.trim()) process.exit(0); // not a git repo yet, or no git
const hooksDir = join(resolve(process.cwd(), r.stdout.trim()), "hooks");
mkdirSync(hooksDir, { recursive: true });
// The secret scan only (global harness: keys never live in a file; Google Secret Manager holds them).
// A failing scan blocks the commit.
// pre-merge-commit covers `git merge` making its own merge commit; a `--no-commit` merge is committed through pre-commit.
const body = "#!/bin/sh\nset -e\nnode scripts/check-secrets.mjs\n";
for (const name of ["pre-commit", "pre-merge-commit"]) {
  const hook = join(hooksDir, name);
  writeFileSync(hook, body);
  chmodSync(hook, 0o755);
}
console.log(`pre-commit and pre-merge-commit hooks installed in ${hooksDir}: secret scan`);
// With core.hooksPath set (here or globally), git runs hooks from there, not from the folder above.
const hooksPath = spawnSync("git", ["config", "core.hooksPath"], { encoding: "utf8" });
if (hooksPath.status === 0 && hooksPath.stdout.trim()) {
  console.warn(`warning: core.hooksPath is ${hooksPath.stdout.trim()}, so git will not run these hooks from ${hooksDir}`);
}

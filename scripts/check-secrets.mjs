#!/usr/bin/env node
// Blocks commits that contain anything that looks like a real secret.
// Rule: keys never live in the codebase. Real values come from Google Secret Manager.
//   node scripts/check-secrets.mjs                 staged content (the pre-commit hook): every added, copied,
//                                                  modified, renamed or type-changed file, read from the index
//                                                  (the blob being committed), not from the file on disk
//   node scripts/check-secrets.mjs --all           every tracked file, as it is on disk (CI, where nothing is staged)
//   node scripts/check-secrets.mjs --range <a>..<b>
//                                                  every line added by each commit in a..b, so a key added in one
//                                                  commit and removed in the next is still caught (the lead runs
//                                                  this on a builder's commits before merging: they become history)
// A file the scan cannot read is blocked and named, never skipped.
import { execFileSync, spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { gunzipSync } from "node:zlib";

// A .gz (for example a recorded test fixture) is scanned decompressed: its bytes
// hide any key from a text read. One the scan cannot open or that
// inflates past 25 MiB is blocked, never skipped.
const MAX_GUNZIP_BYTES = 25 * 1024 * 1024;

const patterns = [
  { name: "Google API key", re: /AIza[0-9A-Za-z\-_]{35}/ },
  { name: "Google OAuth client secret", re: /GOCSPX-[0-9A-Za-z\-_]{20,}/ },
  { name: "Private key block", re: /-----BEGIN (RSA |EC )?PRIVATE KEY-----/ },
  { name: "Service account JSON", re: /"type"\s*:\s*"service_account"/ },
  { name: "Firebase CI token", re: /1\/\/0[0-9A-Za-z\-_]{40,}/ },
  { name: "Generic secret assignment", re: /(SECRET|TOKEN|PASSWORD|PRIVATE_KEY)\s*[=:]\s*['"][^'"\s]{12,}['"]/i },
  { name: "Gemini/Vertex key", re: /(GEMINI|VERTEX|GOOGLE_GENAI)_API_KEY\s*[=:]\s*['"]?[A-Za-z0-9\-_]{20,}/ },
  { name: "Any *_KEY or *_API_KEY assignment", re: /[A-Z0-9_]*(API_KEY|_KEY|_PAT)\s*[=:]\s*['"]?[A-Za-z0-9\-_.]{20,}/ },
  { name: "JSON Web Token", re: /eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/ },
  { name: "Anthropic key", re: /sk-ant-[A-Za-z0-9\-_]{20,}/ },
  { name: "GitHub token", re: /gh[pousr]_[A-Za-z0-9]{30,}/ },
];
const SKIP = /\.(png|jpg|jpeg|gif|webp|mp4|mp3|wav|woff2?|ico|pdf)$/i;

// No exemptions. A web app should load its Firebase web config at run time (for
// example from Hosting's reserved URL /__/firebase/init.json), so no key appears in any file.
const args = process.argv.slice(2);
let failed = false;
const fail = (msg) => { console.error(msg); failed = true; };

const git = (...a) => execFileSync("git", ["-c", "core.quotePath=false", ...a], { maxBuffer: 1024 * 1024 * 1024 });
const zsplit = (buf) => buf.toString("utf8").split("\0").filter(Boolean);

/** Reads many blobs in one `git cat-file --batch`. Returns a Map of object name -> Buffer (missing ones absent). */
function readBlobs(names) {
  const out = new Map();
  if (!names.length) return out;
  const r = spawnSync("git", ["cat-file", "--batch"], { input: names.join("\n") + "\n", maxBuffer: 1024 * 1024 * 1024 });
  if (r.error || r.status !== 0) return out;
  const buf = r.stdout;
  let pos = 0;
  for (const name of names) {
    const nl = buf.indexOf(0x0a, pos);
    if (nl < 0) break;
    const header = buf.subarray(pos, nl).toString("utf8");
    pos = nl + 1;
    const m = header.match(/^[0-9a-f]+ (\w+) (\d+)$/);
    if (!m) continue; // "<name> missing" or "ambiguous": no content follows
    const size = Number(m[2]);
    if (m[1] === "blob") out.set(name, buf.subarray(pos, pos + size));
    pos += size + 1;
  }
  return out;
}

/** Scans one file's content (a Buffer) or added text (a string); `label` names it in the message. */
function scanContent(label, path, content) {
  let text = typeof content === "string" ? content : content.toString("utf8");
  if (/\.gz$/i.test(path) && typeof content !== "string") {
    try {
      text = gunzipSync(content, { maxOutputLength: MAX_GUNZIP_BYTES }).toString("utf8");
    } catch (err) {
      fail(`✖ ${label}: could not be decompressed to scan for secrets (${err.code ?? err.message}).`);
      return;
    }
  }
  for (const { name, re } of patterns) {
    if (re.test(text)) fail(`✖ ${label}: looks like it contains a ${name}. Move it to Secret Manager.`);
  }
}

if (args.includes("--range")) {
  const range = args[args.indexOf("--range") + 1];
  if (!range || range.startsWith("-") || !range.includes("..")) {
    console.error("✖ --range needs <a>..<b>, e.g. --range main..HEAD");
    process.exit(1);
  }
  let commits;
  try {
    commits = git("rev-list", "--reverse", range, "--").toString("utf8").split("\n").filter(Boolean);
  } catch {
    console.error(`✖ --range ${range}: git could not resolve this range.`);
    process.exit(1);
  }
  for (const c of commits) {
    const short = c.slice(0, 7);
    const parents = git("rev-list", "--parents", "-n", "1", c).toString("utf8").trim().split(" ").slice(1);
    const base = parents[0] ?? "--root";
    // Which files the commit added or changed, against its first parent (a merge: everything it brought in).
    const raw = zsplit(git("diff-tree", "-r", "-z", "--raw", "-M", "--no-commit-id", "--diff-filter=ACMRT", ...(parents.length ? [base, c] : ["--root", c])));
    const changed = [];
    for (let i = 0; i < raw.length; ) {
      const meta = raw[i++].replace(/^:/, "").split(" "); // oldmode newmode oldsha newsha status
      const status = meta[4] ?? "";
      if (/^[RC]/.test(status)) i++; // source path, then destination
      const path = raw[i++];
      if (path && !SKIP.test(path)) changed.push({ path, blob: meta[3] });
    }
    if (!changed.length) continue;
    // Added lines per file, from the patch. Binary files have no lines; their whole new blob is scanned.
    const patch = git("diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--src-prefix=a/", "--dst-prefix=b/", "-U0", "-M", "--diff-filter=ACMRT", ...(parents.length ? [base, c] : [git("hash-object", "-t", "tree", "/dev/null").toString("utf8").trim(), c]), "--").toString("utf8");
    const added = new Map();
    const binary = new Set();
    let file = null;
    let inHunk = false;
    for (const line of patch.split("\n")) {
      if (line.startsWith("diff --git ")) { file = null; inHunk = false; continue; }
      if (!inHunk) {
        if (line.startsWith("+++ ")) { file = line === "+++ /dev/null" ? null : line.slice(4).replace(/^"?b\//, "").replace(/"$/, ""); continue; }
        if (line.startsWith("Binary files ")) { const m = line.match(/ and "?b\/(.*?)"? differ$/); if (m) binary.add(m[1]); continue; }
        if (line.startsWith("@@")) inHunk = true;
        continue;
      }
      if (line.startsWith("@@")) continue;
      if (line.startsWith("+") && file) added.set(file, (added.get(file) ?? "") + line.slice(1) + "\n");
    }
    const blobs = readBlobs(changed.filter((f) => binary.has(f.path) || /\.gz$/i.test(f.path)).map((f) => f.blob));
    for (const { path, blob } of changed) {
      const label = `${short} ${path}`;
      if (binary.has(path) || /\.gz$/i.test(path)) {
        const content = blobs.get(blob);
        if (!content) fail(`✖ ${label}: could not be read to scan for secrets.`);
        else scanContent(label, path, content);
      } else if (added.has(path)) {
        scanContent(label, path, added.get(path));
      }
    }
  }
} else if (args.includes("--all")) {
  // Every tracked file, as it is on disk (CI, where nothing is staged).
  for (const file of zsplit(git("ls-files", "-z")).filter((f) => !SKIP.test(f))) {
    let content;
    try {
      content = readFileSync(file);
    } catch (err) {
      if (err.code === "ENOENT") { console.error(`note: ${file} is tracked but deleted on disk; not scanned here`); continue; }
      if (err.code === "EISDIR") continue; // a submodule folder: its own repo
      fail(`✖ ${file}: could not be read to scan for secrets (${err.code ?? err.message}).`);
      continue;
    }
    scanContent(file, file, content);
  }
} else {
  // Staged: the index blob of every added, copied, modified, renamed or type-changed file.
  const files = zsplit(git("diff", "--cached", "--name-only", "-z", "--diff-filter=ACMRT")).filter((f) => !SKIP.test(f));
  const blobs = readBlobs(files.map((f) => `:${f}`));
  for (const file of files) {
    const content = blobs.get(`:${file}`);
    if (!content) { fail(`✖ ${file}: staged, but could not be read to scan for secrets.`); continue; }
    scanContent(file, file, content);
  }
}

if (failed) {
  console.error("\nCommit blocked. Keys are never stored in this codebase.");
  process.exit(1);
}

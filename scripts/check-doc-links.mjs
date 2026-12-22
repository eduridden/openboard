#!/usr/bin/env node
// Checks every relative markdown link under docs/ (or the folder given):
// the target file exists and, for a #anchor into a .md file, the heading exists.
// Usage: node scripts/check-doc-links.mjs [folder | file.md]
// Exits 1 if any link is broken. Links inside fenced code blocks are ignored.
// docs/90-archive/ is skipped: archived files are kept verbatim, links and all, at their old layout.
import fs from 'node:fs';
import path from 'node:path';

const root = process.argv[2] || 'docs';
const walk = (d) =>
  fs.readdirSync(d, { withFileTypes: true }).flatMap((e) =>
    e.isDirectory() ? (path.join(d, e.name) === path.join('docs', '90-archive') ? [] : walk(path.join(d, e.name))) : e.name.endsWith('.md') ? [path.join(d, e.name)] : []);
// GitHub/Azure-style heading slug: lower case, drop punctuation, spaces to hyphens.
const slug = (h) => h.trim().toLowerCase().replace(/[^\p{L}\p{N} _-]/gu, '').replace(/ /g, '-');
const anchors = (f) =>
  new Set(fs.readFileSync(f, 'utf8').split('\n').filter((l) => /^#{1,6} /.test(l)).map((l) => slug(l.replace(/^#+ /, ''))));

let checked = 0;
let broken = 0;
const files = fs.statSync(root).isFile() ? [root] : walk(root);
for (const file of files) {
  const text = fs.readFileSync(file, 'utf8').replace(/```[\s\S]*?```/g, '');
  for (const m of text.matchAll(/\]\(([^)\s]+)\)/g)) {
    const link = m[1];
    if (/^(https?:|mailto:)/.test(link)) continue;
    checked++;
    const [p, anchor] = link.split('#');
    const target = p ? path.resolve(path.dirname(file), p) : path.resolve(file);
    if (!fs.existsSync(target)) { broken++; console.log(`MISSING     ${file} -> ${link}`); continue; }
    if (anchor && target.endsWith('.md') && !anchors(target).has(anchor)) {
      broken++; console.log(`BAD ANCHOR  ${file} -> ${link}`);
    }
  }
}
console.log(`${checked} relative links checked, ${broken} broken`);
process.exit(broken ? 1 : 0);

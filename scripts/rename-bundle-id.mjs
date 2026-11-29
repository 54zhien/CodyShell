#!/usr/bin/env node
// Rename the iOS bundle identity of this tree.
//
// Order matters: container identifiers embed the base id, so they are rewritten
// before the base id itself. Comments that merely mention the upstream project
// ("OpenMinis#83") are untouched because they do not contain `com.openminis`.
//
// Usage:
//   node scripts/rename-bundle-id.mjs --from com.openminis.app --to com.imzhien.cody
//   node scripts/rename-bundle-id.mjs --from com.openminis.app --to com.imzhien.cody --apply

import fs from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
const arg = (name, fallback) => {
  const i = argv.indexOf(`--${name}`);
  return i >= 0 && argv[i + 1] ? argv[i + 1] : fallback;
};

const from = arg('from', 'com.openminis.app');
const to = arg('to', 'com.imzhien.cody');
const apply = argv.includes('--apply');

if (!from.includes('.') || !to.includes('.')) {
  console.error('both --from and --to need a reverse-DNS value');
  process.exit(2);
}

const root = process.cwd();
const roots = ['src/ios', 'scripts', 'BUILDING.md', 'README.md'];
const exts = new Set(['.swift', '.plist', '.entitlements', '.pbxproj', '.xcconfig', '.strings', '.json', '.md', '.sh']);
const skip = /(^|[\\/])(\.git|deps|build|Pods|node_modules)([\\/]|$)|MinisTests|MinisUITests/;

const files = [];
function walk(p) {
  if (!fs.existsSync(p)) return;
  const st = fs.statSync(p);
  if (st.isDirectory()) {
    for (const name of fs.readdirSync(p)) walk(path.join(p, name));
    return;
  }
  if (!exts.has(path.extname(p))) return;
  if (skip.test(path.relative(root, p))) return;
  files.push(p);
}

for (const r of roots) walk(path.join(root, r));

const fromGroup = `group.${from}`;
const fromICloud = `iCloud.${from}`;
const toGroup = `group.${to}`;
const toICloud = `iCloud.${to}`;

const rules = [
  [fromGroup, toGroup],
  [fromICloud, toICloud],
  [from, to],
  // test targets / helper ids that hang off the vendor prefix
  // test targets and helper ids that hang off the vendor prefix
  ['com.openminis.', 'com.imzhien.cody.'],
  ['com.openminis', 'com.imzhien.cody'],
];

let changedFiles = 0;
let changedOccurrences = 0;
const perFile = [];

for (const file of files) {
  const before = fs.readFileSync(file, 'utf8');
  let after = before;
  for (const [a, b] of rules) after = after.split(a).join(b);
  if (after === before) continue;

  const occurrences = rules.reduce((n, [a]) => n + before.split(a).length - 1, 0);
  changedFiles += 1;
  changedOccurrences += occurrences;
  perFile.push([path.relative(root, file), occurrences]);
  if (apply) fs.writeFileSync(file, after);
}

perFile.sort((a, b) => b[1] - a[1]);
console.log(`${apply ? 'applied' : 'dry-run'}: ${changedOccurrences} occurrences in ${changedFiles} files`);
for (const [f, n] of perFile.slice(0, 20)) console.log(`  ${n.toString().padStart(3)}  ${f}`);
if (!apply) console.log('\nre-run with --apply to write');

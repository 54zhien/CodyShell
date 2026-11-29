#!/usr/bin/env node
// Extract the native boundary surface a recovered Valdi bundle expects from its host.
//
// For every module import that has no JS file in the bundle (see analyze.mjs), find the
// local binding(s) and collect how the JS uses them: properties read, methods called,
// constructor use, direct invocation. Minified code makes this heuristic, so every row
// keeps the call-site count and the modules it came from.
//
// Usage: node scripts/valdi/native-surface.mjs <valdi-root> [out-dir]

import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(process.argv[2] ?? '');
const outDir = path.resolve(process.argv[3] ?? path.join(process.cwd(), 'analysis', 'valdi'));

if (!process.argv[2] || !fs.existsSync(root)) {
  console.error('usage: node scripts/valdi/native-surface.mjs <valdi-root> [out-dir]');
  process.exit(2);
}

const logicalName = (f) => f.replace(/\.js$/, '').split('__').join('/');

const moduleNames = fs
  .readdirSync(root, { withFileTypes: true })
  .filter((d) => d.isDirectory())
  .map((d) => d.name);

const filesByModule = new Map();
for (const mod of moduleNames) {
  const dir = path.join(root, mod);
  filesByModule.set(
    mod,
    fs.readdirSync(dir, { withFileTypes: true })
      .filter((e) => e.isFile() && e.name.endsWith('.js'))
      .map((e) => ({ file: e.name, logical: logicalName(e.name) })),
  );
}

const BINDING = /([A-Za-z_$][\w$]*)=require\("([^"]+)"\)/g;

function resolveSpecifier(fromModule, fromLogical, spec) {
  let targetModule;
  let rel;
  if (spec.startsWith('.')) {
    targetModule = fromModule;
    rel = path.posix.normalize(path.posix.join(path.posix.dirname(fromLogical), spec));
  } else {
    const slash = spec.indexOf('/');
    if (slash < 0) {
      targetModule = null;
      rel = spec;
    } else {
      targetModule = spec.slice(0, slash);
      rel = spec.slice(slash + 1);
    }
  }
  const resolved =
    targetModule !== null &&
    filesByModule.has(targetModule) &&
    filesByModule.get(targetModule).some((f) => f.logical === rel);
  return { targetModule, rel, resolved };
}

/** spec -> { spec, module, path, bindings:Set, members:Map<name,{calls,reads,modules:Set}>, constructed, invoked } */
const surface = new Map();

function entryFor(spec, targetModule, rel) {
  let e = surface.get(spec);
  if (!e) {
    e = {
      spec,
      module: targetModule,
      path: rel,
      members: new Map(),
      constructed: 0,
      invoked: 0,
      modules: new Set(),
    };
    surface.set(spec, e);
  }
  return e;
}

for (const mod of moduleNames) {
  const dir = path.join(root, mod);
  for (const { file, logical } of filesByModule.get(mod)) {
    const text = fs.readFileSync(path.join(dir, file), 'utf8');
    const bindings = [];
    const identToSpecs = new Map();
    const specsForIdent = (text, ident) => { const s = identToSpecs.get(ident); return s && s.size === 1 ? [...s] : []; };
    for (const m of text.matchAll(BINDING)) {
      const [, ident, spec] = m;
      const { targetModule, rel, resolved } = resolveSpecifier(mod, logical, spec);
      if (resolved) continue;
      const e = entryFor(spec, targetModule, rel);
      e.modules.add(mod);
      e.bindings ??= new Set();
      e.bindings.add(ident);
      bindings.push(ident);
      const bucket = identToSpecs.get(ident) ?? new Set();
      bucket.add(spec);
      identToSpecs.set(ident, bucket);
    }
    if (bindings.length === 0) continue;
    for (const ident of new Set(bindings)) {
      const escaped = ident.replace(/[$]/g, '\\$');
      // Constructor use: new X(
      for (const _ of text.matchAll(new RegExp(`new\\s+${escaped}\\s*\\(`, 'g'))) {
        for (const spec of specsForIdent(text, ident)) {
          const e = surface.get(spec);
          if (e) e.constructed += 1;
        }
      }
      // Direct invocation: X(  (not preceded by . or word char, not `new X(`)
      for (const _ of text.matchAll(new RegExp(`(?<![.\\w$])${escaped}\\s*\\(`, 'g'))) {
        for (const spec of specsForIdent(text, ident)) {
          const e = surface.get(spec);
          if (e) e.invoked += 1;
        }
      }
      // Member access: X.name  /  X['name']  /  X?.name
      for (const m of text.matchAll(new RegExp(`${escaped}\\s*\\??\\.\\s*([A-Za-z_$][\\w$]*)`, 'g'))) {
        const name = m[1];
        if (['call', 'apply', 'bind'].includes(name)) continue;
        for (const spec of specsForIdent(text, ident)) {
          const e = surface.get(spec);
          if (!e) continue;
          const row = e.members.get(name) ?? { calls: 0, reads: 0, modules: new Set() };
          const after = text.slice(m.index + m[0].length);
          if (/^\s*(\(|\?\.\()/.test(after)) row.calls += 1;
          else row.reads += 1;
          row.modules.add(mod);
          e.members.set(name, row);
        }
      }
      for (const m of text.matchAll(new RegExp(`${escaped}\\s*\\[\\s*"([A-Za-z_$][\\w$]*)"\\s*\\]`, 'g'))) {
        const name = m[1];
        for (const spec of specsForIdent(text, ident)) {
          const e = surface.get(spec);
          if (!e) continue;
          const row = e.members.get(name) ?? { calls: 0, reads: 0, modules: new Set() };
          row.reads += 1;
          row.modules.add(mod);
          e.members.set(name, row);
        }
      }
    }
  }
}


const rows = [...surface.values()]
  .map((e) => ({
    spec: e.spec,
    module: e.module,
    path: e.path,
    modules: [...e.modules].sort(),
    constructed: e.constructed,
    invoked: e.invoked,
    members: [...e.members.entries()]
      .map(([name, r]) => ({ name, calls: r.calls, reads: r.reads, modules: [...r.modules].sort() }))
      .sort((a, b) => b.calls + b.reads - (a.calls + a.reads) || a.name.localeCompare(b.name)),
  }))
  .sort((a, b) => b.modules.length - a.modules.length || a.spec.localeCompare(b.spec));

fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(path.join(outDir, 'native-surface.json'), JSON.stringify(rows, null, 2));

const totalMembers = rows.reduce((a, r) => a + r.members.length, 0);
const out = [];
out.push('# Native surface expected by the recovered Valdi shell', '');
out.push(`- native modules: **${rows.length}**`);
out.push(`- distinct members referenced: **${totalMembers}**`, '');
out.push('| specifier | used by | members (calls/reads) |', '|---|---:|---|');
for (const r of rows) {
  const members = r.members
    .slice(0, 14)
    .map((m) => `\`${m.name}\`${m.calls ? `/${m.calls}c` : ''}${m.reads ? `/${m.reads}r` : ''}`)
    .join(', ');
  const more = r.members.length > 14 ? `, +${r.members.length - 14}` : '';
  const shape = [r.constructed ? `new×${r.constructed}` : '', r.invoked ? `call×${r.invoked}` : '']
    .filter(Boolean)
    .join(' ');
  out.push(`| \`${r.spec}\` | ${r.modules.length} | ${members}${more}${shape ? ` — ${shape}` : ''} |`);
}
out.push('');
fs.writeFileSync(path.join(outDir, 'native-surface.md'), out.join('\n'));

console.log(`native modules=${rows.length} members=${totalMembers}`);
console.log(`wrote ${path.join(outDir, 'native-surface.json')}`);
console.log(`wrote ${path.join(outDir, 'native-surface.md')}`);

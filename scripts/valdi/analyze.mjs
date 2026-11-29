#!/usr/bin/env node
// Analyze a recovered Valdi bundle tree (one directory per .valdimodule, JS files
// flattened as `src__a__b.js` for the module path `src/a/b`).
//
// Emits:
//   - modules.json      per-module inventory (files, bytes, requires, unresolved deps)
//   - graph.json        resolved module graph + external boundary surface
//   - summary.md        human-readable report
//
// Usage: node scripts/valdi/analyze.mjs <valdi-root> [out-dir]

import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(process.argv[2] ?? '');
const outDir = path.resolve(process.argv[3] ?? path.join(process.cwd(), 'analysis', 'valdi'));

if (!process.argv[2] || !fs.existsSync(root)) {
  console.error('usage: node scripts/valdi/analyze.mjs <valdi-root> [out-dir]');
  process.exit(2);
}

/** `src__components__Text.js` -> `src/components/Text` */
const logicalName = (fileName) => fileName.replace(/\.js$/, '').split('__').join('/');

const moduleNames = fs
  .readdirSync(root, { withFileTypes: true })
  .filter((d) => d.isDirectory())
  .map((d) => d.name)
  .sort();

/** module -> { files: Map<logical, {file, bytes}>, assets, bytes } */
const modules = new Map();
for (const mod of moduleNames) {
  const dir = path.join(root, mod);
  const entries = fs.readdirSync(dir, { withFileTypes: true }).filter((e) => e.isFile());
  const files = new Map();
  let bytes = 0;
  for (const e of entries) {
    if (!e.name.endsWith('.js')) continue;
    const size = fs.statSync(path.join(dir, e.name)).size;
    files.set(logicalName(e.name), { file: e.name, bytes: size });
    bytes += size;
  }
  const assets = entries
    .filter((e) => !e.name.endsWith('.js') && e.name !== 'hash')
    .map((e) => ({ name: e.name, bytes: fs.statSync(path.join(dir, e.name)).size }));
  modules.set(mod, { name: mod, dir, files, bytes, assets, requires: [], unresolved: [] });
}

/**
 * Resolve one specifier as seen from `fromLogical` inside module `fromModule`.
 * Returns { module, path, resolved }.
 */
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
    modules.has(targetModule) &&
    modules.get(targetModule).files.has(rel);
  return { module: targetModule, path: rel, resolved };
}

const RE_REQUIRE = /require\("([^"]+)"\)/g;

for (const mod of modules.values()) {
  const seen = new Map();
  for (const [logical, info] of mod.files) {
    const text = fs.readFileSync(path.join(mod.dir, info.file), 'utf8');
    for (const m of text.matchAll(RE_REQUIRE)) {
      const spec = m[1];
      if (seen.has(spec)) continue;
      seen.set(spec, resolveSpecifier(mod.name, logical, spec));
      mod.requires.push({ spec, ...seen.get(spec) });
    }
  }
  mod.unresolved = mod.requires.filter((r) => !r.resolved);
}

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------

const totalBytes = [...modules.values()].reduce((a, m) => a + m.bytes, 0);
const totalFiles = [...modules.values()].reduce((a, m) => a + m.files.size, 0);

const allUnresolved = new Map();
for (const mod of modules.values()) {
  for (const u of mod.unresolved) {
    const entry = allUnresolved.get(u.spec) ?? { spec: u.spec, module: u.module, path: u.path, from: new Set() };
    entry.from.add(mod.name);
    allUnresolved.set(u.spec, entry);
  }
}

const inbound = new Map();
for (const mod of modules.values()) {
  for (const r of mod.requires) {
    if (!r.resolved || r.module === mod.name) continue;
    const set = inbound.get(r.module) ?? new Set();
    set.add(mod.name);
    inbound.set(r.module, set);
  }
}

const inventory = {
  root,
  totals: { modules: modules.size, files: totalFiles, bytes: totalBytes },
  modules: [...modules.values()]
    .map((m) => ({
      name: m.name,
      files: m.files.size,
      bytes: m.bytes,
      assets: m.assets,
      requires: m.requires.length,
      unresolved: m.unresolved.length,
      dependedOnBy: [...(inbound.get(m.name) ?? [])].sort(),
    }))
    .sort((a, b) => b.bytes - a.bytes),
};

const graph = {
  modules: Object.fromEntries(
    [...modules.values()].map((m) => [
      m.name,
      {
        files: [...m.files.keys()].sort(),
        resolved: m.requires.filter((r) => r.resolved).map((r) => ({ spec: r.spec, module: r.module, path: r.path })),
        unresolved: m.unresolved.map((r) => r.spec),
      },
    ]),
  ),
  externalSurface: [...allUnresolved.values()]
    .map((u) => ({ spec: u.spec, module: u.module, path: u.path, requiredBy: [...u.from].sort() }))
    .sort((a, b) => b.requiredBy.length - a.requiredBy.length || a.spec.localeCompare(b.spec)),
};

fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(path.join(outDir, 'modules.json'), JSON.stringify(inventory, null, 2));
fs.writeFileSync(path.join(outDir, 'graph.json'), JSON.stringify(graph, null, 2));

const kib = (n) => `${(n / 1024).toFixed(1)} KiB`;
const out = [];
out.push('# Valdi bundle analysis', '');
out.push(`Source tree: \`${root}\``, '');
out.push(`- modules: **${modules.size}**`);
out.push(`- JS files: **${totalFiles}**`);
out.push(`- JS bytes: **${kib(totalBytes)}**`);
out.push(`- distinct unresolved import specifiers: **${allUnresolved.size}**`, '');
out.push('## Modules by size', '', '| module | files | bytes | unresolved | depended on by |', '|---|---:|---:|---:|---:|');
for (const m of inventory.modules) {
  out.push(`| \`${m.name}\` | ${m.files} | ${kib(m.bytes)} | ${m.unresolved} | ${m.dependedOnBy.length} |`);
}
out.push('', '## External surface (imports with no JS in the bundle)', '',
  'These are the modules the UI expects the native host to provide.', '',
  '| specifier | module | path | referenced by |', '|---|---|---|---|');
for (const u of graph.externalSurface) {
  const by = u.requiredBy.length > 6
    ? `${u.requiredBy.slice(0, 6).join(', ')} +${u.requiredBy.length - 6}`
    : u.requiredBy.join(', ');
  out.push(`| \`${u.spec}\` | ${u.module ?? '—'} | ${u.path} | ${by} |`);
}
out.push('');
fs.writeFileSync(path.join(outDir, 'summary.md'), out.join('\n'));

console.log(`modules=${modules.size} files=${totalFiles} bytes=${totalBytes} external=${allUnresolved.size}`);
console.log(`wrote ${path.join(outDir, 'modules.json')}`);
console.log(`wrote ${path.join(outDir, 'graph.json')}`);
console.log(`wrote ${path.join(outDir, 'summary.md')}`);

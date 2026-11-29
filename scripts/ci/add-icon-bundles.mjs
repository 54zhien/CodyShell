// Add the Icon Composer bundles (AppIcon / AppIcon-Light / AppIcon-Dark) to the
// Minis target: file references, Resources build files, main group entries and
// the alternate-app-icon build setting. Idempotent: refuses to run twice.

import fs from 'node:fs';

const p = process.argv[2] ?? 'src/ios/Minis.xcodeproj/project.pbxproj';
let text = fs.readFileSync(p, 'utf8');

const IDS = [
  ['AppIcon.icon', 'AE15AC5407FE4DBBB622CE11', 'AE15AC5407FE4DBBB622CF11'],
  ['AppIcon-Light.icon', 'AE15AC5407FE4DBBB622CE12', 'AE15AC5407FE4DBBB622CF12'],
  ['AppIcon-Dark.icon', 'AE15AC5407FE4DBBB622CE13', 'AE15AC5407FE4DBBB622CF13'],
];

if (text.includes('AE15AC5407FE4DBBB622CE11')) {
  console.log('already patched');
  process.exit(0);
}

const tab = (n) => '\t'.repeat(n);

// 1. PBXBuildFile
const buildLines = IDS.map(
  ([name, ref, build]) =>
    `${tab(2)}${build} /* ${name} in Resources */ = {isa = PBXBuildFile; fileRef = ${ref} /* ${name} */; };\n`,
).join('');
text = text.replace('/* Begin PBXBuildFile section */\n', `/* Begin PBXBuildFile section */\n${buildLines}`);

// 2. PBXFileReference
const refLines = IDS.map(
  ([name, ref]) =>
    `${tab(2)}${ref} /* ${name} */ = {isa = PBXFileReference; lastKnownFileType = folder.iconcomposer.icon; name = ${name}; path = Resources/${name}; sourceTree = "<group>"; };\n`,
).join('');
text = text.replace('/* Begin PBXFileReference section */\n', `/* Begin PBXFileReference section */\n${refLines}`);

// 3. main group children
const anchor = `${tab(4)}AA26BD0E2F2E5FA500AECF2D /* Frameworks */,\n`;
if (!text.includes(anchor)) throw new Error('main group anchor not found');
const groupLines = IDS.map(([name, ref]) => `${tab(4)}${ref} /* ${name} */,\n`).join('');
text = text.replace(anchor, anchor + groupLines);

// 4. app target Resources phase
const phase = /(E51000042 \/\* Resources \*\/ = \{\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = \d+;\n\t\t\tfiles = \(\n)/;
const m = text.match(phase);
if (!m) throw new Error('Minis Resources phase not found');
const phaseLines = IDS.map(([name, , build]) => `${tab(4)}${build} /* ${name} in Resources */,\n`).join('');
text = text.replace(phase, `$1${phaseLines}`);

// 5. alternate app icon names next to APPICON_NAME
const setting = 'ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;';
const count = text.split(setting).length - 1;
if (count !== 2) throw new Error(`expected 2 app icon settings, found ${count}`);
text = text.split(setting).join(
  `${setting}\n${tab(4)}ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = (\n${tab(5)}AppIcon-Dark,\n${tab(5)}AppIcon-Light,\n${tab(4)});`,
);

fs.writeFileSync(p, text);
console.log('patched project.pbxproj');

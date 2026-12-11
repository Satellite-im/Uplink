#!/usr/bin/env node
// Builds every example the SDK pages show against the SDK's own libraries, so a page never shows code that no longer
// compiles: TypeScript with tsc, Rust with cargo, Go with go vet, Dart with dart analyze.
//
//   node sdk/check.mjs <uplink-sdk checkout> [ts|rust|go|dart …]
//
// Each example is a whole program (sdk/<language>/<name>.<ext>); a page shows it whole or one `// #region name` of it.
// The install snippets (.sh, .toml, .yaml) are shown as they are and not built.
import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const [sdkArg, ...only] = process.argv.slice(2);
if (!sdkArg) {
  console.error('node sdk/check.mjs <uplink-sdk checkout> [ts|rust|go|dart …]');
  process.exit(2);
}
const SDK = resolve(sdkArg);
if (!existsSync(join(SDK, 'core/src/lib.rs'))) {
  console.error(`${SDK} is not an uplink-sdk checkout`);
  process.exit(2);
}
const want = (l) => !only.length || only.includes(l);
const files = (lang, ext) => readdirSync(join(HERE, lang)).filter((f) => f.endsWith(ext)).sort();
function run(cmd, args, cwd, env = {}) {
  try {
    execFileSync(cmd, args, { cwd, stdio: 'inherit', env: { ...process.env, ...env } });
  } catch {
    console.error(`An example does not build: ${cmd} ${args.join(' ')} failed (in ${cwd})`);
    process.exit(1);
  }
}
const tmp = mkdtempSync(join(tmpdir(), 'uplink-sdk-docs-'));
const done = [];

if (want('ts')) {
  const dir = join(tmp, 'ts');
  mkdirSync(dir);
  const names = files('ts', '.ts');
  for (const f of names) copyFileSync(join(HERE, 'ts', f), join(dir, f));
  writeFileSync(join(dir, 'tsconfig.json'), JSON.stringify({
    compilerOptions: {
      target: 'ES2022', module: 'ESNext', moduleResolution: 'Bundler', strict: true, noEmit: true, skipLibCheck: true,
      allowImportingTsExtensions: true, types: ['node'], typeRoots: [join(SDK, 'js/node_modules/@types')],
      paths: { '@satellite-im/uplink-sdk': [join(SDK, 'js/src/index.ts')] },
    },
    files: names,
  }));
  run(join(SDK, 'js/node_modules/.bin/tsc'), ['-p', '.'], dir);
  done.push(`TypeScript ${names.length}`);
}

if (want('rust')) {
  const dir = join(tmp, 'rust');
  mkdirSync(join(dir, 'examples'), { recursive: true });
  mkdirSync(join(dir, 'src'));
  writeFileSync(join(dir, 'src/lib.rs'), '');
  const names = files('rust', '.rs');
  for (const f of names) copyFileSync(join(HERE, 'rust', f), join(dir, 'examples', f.replace(/-/g, '_')));
  writeFileSync(join(dir, 'Cargo.toml'), `[package]\nname = "sdk-docs-check"\nversion = "0.0.0"\nedition = "2021"\n\n[dependencies]\nuplink-core = { path = ${JSON.stringify(join(SDK, 'core'))} }\ntokio = { version = "1", features = ["full"] }\nserde_json = "1"\n\n[workspace]\n`);
  copyFileSync(join(SDK, 'Cargo.lock'), join(dir, 'Cargo.lock'));
  run('cargo', ['build', '--quiet', '--examples'], dir, { CARGO_TARGET_DIR: join(SDK, 'target/docs-check') });
  done.push(`Rust ${names.length}`);
}

if (want('go')) {
  const dir = join(tmp, 'go');
  mkdirSync(dir);
  const names = files('go', '.go');
  for (const f of names) {
    mkdirSync(join(dir, f.replace(/\.go$/, '')));
    copyFileSync(join(HERE, 'go', f), join(dir, f.replace(/\.go$/, ''), 'main.go'));
  }
  writeFileSync(join(dir, 'go.mod'), `module sdkdocscheck\n\ngo 1.22\n\nrequire github.com/UplinkMessenger/uplink-sdk/go v0.0.0\n\nreplace github.com/UplinkMessenger/uplink-sdk/go => ${join(SDK, 'go')}\n`);
  copyFileSync(join(SDK, 'go/go.sum'), join(dir, 'go.sum'));
  run('go', ['mod', 'tidy'], dir);
  run('go', ['vet', './...'], dir);
  done.push(`Go ${names.length}`);
}

if (want('dart')) {
  const dir = join(tmp, 'dart');
  mkdirSync(join(dir, 'bin'), { recursive: true });
  const names = files('dart', '.dart');
  for (const f of names) copyFileSync(join(HERE, 'dart', f), join(dir, 'bin', f.replace(/-/g, '_')));
  writeFileSync(join(dir, 'pubspec.yaml'), `name: sdk_docs_check\npublish_to: none\nenvironment:\n  sdk: ^3.5.0\ndependencies:\n  uplink_sdk:\n    path: ${join(SDK, 'dart')}\n`);
  run('dart', ['pub', 'get', '--offline'], dir);
  run('dart', ['analyze', '--fatal-infos'], dir);
  done.push(`Dart ${names.length}`);
}

console.log(`ok, every example builds: ${done.join(', ')}`);

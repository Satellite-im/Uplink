// lib/inbox/helper_pins.g.dart, read and written: the helpers a computer fetches, each held to its SHA-256
// (lib/inbox/helper_store.dart). tool/release-helpers.mjs writes it once a helper is published and served; the
// release scripts read it to leave a pinned helper out of the app (tool/release-mac.mjs).
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export const PINS_FILE = 'lib/inbox/helper_pins.g.dart';

const ROW = /^\s*'([a-z0-9-]+\/[a-z0-9-]+)': HelperPin\(file: '([^']+)', version: '([^']+)', sha256: '([0-9a-f]{64})', bytes: (\d+)\),$/;

/** The pins in the file under [root], by `<platform>/<name>`: `{ file, version, sha256, bytes }` each. */
export function readPins(root) {
  const path = join(root, PINS_FILE);
  const pins = {};
  if (!existsSync(path)) return pins;
  for (const line of readFileSync(path, 'utf8').split('\n')) {
    const m = ROW.exec(line);
    if (m) pins[m[1]] = { file: m[2], version: m[3], sha256: m[4], bytes: Number(m[5]) };
  }
  return pins;
}

/** The file's text for [pins], its keys in order so two writes of the same pins are the same file. */
export function pinsText(pins) {
  const rows = Object.keys(pins)
    .sort()
    .map((key) => {
      const p = pins[key];
      if (!/^[a-z0-9-]+\/[a-z0-9-]+$/.test(key) || !/^[0-9a-f]{64}$/.test(p.sha256) || !Number.isInteger(p.bytes) || p.bytes <= 0 || /['\\$\n]/.test(`${p.file}${p.version}`)) {
        throw new Error(`${key} is not a pin: ${JSON.stringify(p)}`);
      }
      return `  '${key}': HelperPin(file: '${p.file}', version: '${p.version}', sha256: '${p.sha256}', bytes: ${p.bytes}),`;
    });
  return `// Written by tool/release-helpers.mjs: the helpers a computer fetches, each held to its SHA-256. Do not edit by hand.
//
// A key is \`<platform>/<name>\` (lib/inbox/helper_store.dart, HelperStore.here): 'mac-arm64/signal'. Empty until the
// helpers are first published apart from the app: with no pin for a helper, the app looks for it beside itself, as it
// always did.
import 'helper_store.dart' show HelperPin;

const Map<String, HelperPin> helperPins = {${rows.length ? `\n${rows.join('\n')}\n` : ''}};
`;
}

export function writePins(root, pins) {
  writeFileSync(join(root, PINS_FILE), pinsText(pins));
}

/** Where the helper [name]'s source is, under the checkout: the name the app asks for it by is not always its folder's. */
export const sourceOf = (name) => `sidecar/${{ gm: 'gmessages', tdjson: 'telegram' }[name] ?? name}`;

/**
 * The version of [name]'s source in the checkout at [root]: what its folder holds, as git names it (the folder's tree,
 * twelve digits), so the same source is the same version wherever it is checked out, in the bridges' own repository or
 * copied into another (the Windows workflow asks git the same). Null where git cannot say: no checkout of the
 * bridges, or their files copied in without git. A pin is for one version of the source: where the source has moved
 * on, or cannot be told, the pinned file is not the helper this build should run.
 */
export function sourceVersion(root, name) {
  const asked = spawnSync('git', ['-C', join(root, sourceOf(name)), 'rev-parse', '--verify', '-q', 'HEAD:./'], { encoding: 'utf8' });
  const tree = asked.status === 0 ? asked.stdout.trim() : '';
  return /^[0-9a-f]{40}$/.test(tree) ? tree.slice(0, 12) : null;
}

/** The pins a Mac app would need for [name] to be fetched by every Mac that could run it. */
const macPins = (pins, name) => [pins[`mac-arm64/${name}`], ...(name === 'gm' ? [pins['mac-x64/gm']] : [])];

/**
 * Whether a Mac app leaves [name] out because every Mac that could run it fetches it: pinned for Apple silicon, and
 * for Intel too where the app carried it for both (the Google Messages helper alone), and pinned for [version], the
 * source this build has ([sourceVersion]). A helper pinned for other source is carried in the app, where the app
 * finds it first: a release never runs a helper older than its source.
 */
export function macFetches(pins, name, version) {
  return macPins(pins, name).every((p) => Boolean(p) && version != null && p.version === version);
}

/** [name] is pinned for the Mac, but for other source than [version]: it is carried, and wants publishing again. */
export function macStale(pins, name, version) {
  return macPins(pins, name).every(Boolean) && !macFetches(pins, name, version);
}

/**
 * The helpers pinned for [platform] for other source than the checkout at [root] has, or where that cannot be told: the
 * same check as the Mac's ([macFetches]), for a computer whose app carries none. A Linux release is refused over one,
 * as it has nothing beside it to run in its place.
 */
export function staleFor(pins, platform, root, version = (name) => sourceVersion(root, name)) {
  return Object.keys(pins)
    .filter((key) => key.startsWith(`${platform}/`))
    .map((key) => key.slice(platform.length + 1))
    .filter((name) => pins[`${platform}/${name}`].version !== version(name));
}

/** Beside helpers built elsewhere, what each was built from: `{ "<file>": { "version", "sha256" } }`, written by the build. */
export const BUILT_FROM = 'built-from.json';

/**
 * Why the [file] in [folder], built elsewhere, is not the helper this checkout's source ([version]) makes, or null
 * where the build that made it says it is. The build's word is for that one file, by its SHA-256, so a paper from one
 * build beside another's files says nothing for them.
 */
export function notBuiltFrom(folder, file, version) {
  const paper = join(folder, BUILT_FROM);
  if (!existsSync(paper)) return `${folder} has no ${BUILT_FROM}: the build that made ${file} does not say what from. Build it again with the workflow as it is now`;
  let said;
  try {
    // PowerShell may put a byte-order mark first.
    said = JSON.parse(readFileSync(paper, 'utf8').replace(/^\uFEFF/, ''))[file];
  } catch {
    return `${paper} cannot be read`;
  }
  if (!said?.version || !said?.sha256) return `${BUILT_FROM} says nothing of ${file}`;
  const is = createHash('sha256').update(readFileSync(join(folder, file))).digest('hex');
  if (said.sha256.toLowerCase() !== is) return `${file} is not the file ${BUILT_FROM} tells of`;
  if (said.version !== version) return `${file} was built from ${said.version}, and the source here is ${version}`;
  return null;
}

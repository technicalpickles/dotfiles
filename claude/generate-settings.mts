// Generates ~/.claude/settings.json from claude/roles + claude/stacks (+ the private overlay).
// Port of generate_settings in claudeconfig.sh. buildSettings is pure; the loader and main do the I/O.

import { execFileSync } from 'node:child_process';
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  writeFileSync,
} from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export type Json =
  | null
  | boolean
  | number
  | string
  | Json[]
  | { [key: string]: Json };
export type JsonObject = { [key: string]: Json };

export type SourceKind = 'base' | 'role' | 'stack' | 'overlay';
export interface Source {
  kind: SourceKind;
  name: string;
  json: JsonObject;
}

export interface Env {
  home: string;
  darwin: { userTempDir: string; userCacheDir: string } | null;
}

// What each kind of source is allowed to contribute. The bash version spelled this out as
// four hand-written merge blocks, which is how stacks ended up unable to set env or hooks.
const CONTRIBUTES: Record<
  SourceKind,
  {
    settings: boolean;
    permissionScalars: boolean;
    appendHooks: boolean;
    notSettings: string[];
  }
> = {
  base: {
    settings: true,
    permissionScalars: true,
    appendHooks: false,
    notSettings: [],
  },
  role: {
    settings: true,
    permissionScalars: true,
    appendHooks: false,
    notSettings: [],
  },
  stack: {
    settings: false,
    permissionScalars: false,
    appendHooks: false,
    notSettings: [],
  },
  overlay: {
    settings: true,
    permissionScalars: true,
    appendHooks: true,
    notSettings: ['mcpServers', 'hooks'],
  },
};

const ALWAYS_NOT_SETTINGS = [
  'permissions',
  'sandbox',
  'autoMode',
  'requiresPrivateOverlay',
];
const LOCAL_ONLY_KEYS = [
  'enabledPlugins',
  'extraKnownMarketplaces',
  'pluginConfigs',
];
const AUTO_LISTS = ['allow', 'soft_deny', 'hard_deny'] as const;
const HOST_PATTERN = /^[A-Za-z0-9*][A-Za-z0-9._-]*(:[0-9]+)?$/;

const isObject = (v: Json | undefined): v is JsonObject =>
  typeof v === 'object' && v !== null && !Array.isArray(v);

function jsonEqual(a: Json | undefined, b: Json | undefined): boolean {
  if (Array.isArray(a) && Array.isArray(b))
    return a.length === b.length && a.every((x, i) => jsonEqual(x, b[i]));
  if (isObject(a) && isObject(b)) {
    const keys = Object.keys(a);
    return (
      keys.length === Object.keys(b).length &&
      keys.every((k) => k in b && jsonEqual(a[k], b[k]))
    );
  }
  return a === b;
}

// jq's `*`: objects merge recursively, anything else (arrays, null) is replaced.
export function deepMerge(left: JsonObject, right: JsonObject): JsonObject {
  const out: JsonObject = { ...left };
  for (const [key, value] of Object.entries(right)) {
    const current = out[key];
    out[key] =
      isObject(current) && isObject(value) ? deepMerge(current, value) : value;
  }
  return out;
}

function strings(value: Json | undefined, where: string): string[] {
  if (value === undefined || value === null || value === false) return [];
  if (!Array.isArray(value) || value.some((x) => typeof x !== 'string')) {
    throw new Error(`${where}: expected an array of strings`);
  }
  return value as string[];
}

const codePointCompare = (a: string, b: string): number =>
  a < b ? -1 : a > b ? 1 : 0;
const sortedUnique = (xs: string[]): string[] =>
  [...new Set(xs)].sort(codePointCompare);
const uniqueKeepFirst = (xs: string[]): string[] => [...new Set(xs)];

// Sandbox keys that merge like settings. network.allowedDomains and filesystem.allowWrite are
// arrays that concat; the rest of `filesystem` was never read, so it is dropped here too.
function sandboxScalars(sandbox: JsonObject): JsonObject {
  const { network, filesystem: _filesystem, ...rest } = sandbox;
  const out: JsonObject = { ...rest };
  if (isObject(network)) {
    const { allowedDomains: _allowedDomains, ...networkRest } = network;
    out.network = networkRest;
  }
  return out;
}

// autoMode.environment is header-grouped: "### Org-wide" / "### User-specific" followed by
// "**Label**: value" bullets. A later bullet with the same label replaces the earlier one in place.
function regroupEnvironment(lines: string[]): string[] {
  const labelOf = (s: string): string | null =>
    /^\*\*([^*]+)\*\*\s*:/.exec(s)?.[1] ?? null;
  const sections = new Map<string, string[]>();
  const section = (header: string): string[] => {
    let s = sections.get(header);
    if (!s) sections.set(header, (s = []));
    return s;
  };
  let current: string | null = null;
  for (const line of lines) {
    if (line.startsWith('### ')) {
      current = line;
      section(line);
      continue;
    }
    const bullets = section(current ?? '### Org-wide');
    const label = labelOf(line);
    if (label === null) {
      if (!bullets.includes(line)) bullets.push(line);
      continue;
    }
    const at = bullets.findIndex((b) => labelOf(b) === label);
    if (at < 0) bullets.push(line);
    else bullets[at] = line;
  }
  return [...sections].flatMap(([header, bullets]) => [header, ...bullets]);
}

const withDefaultsSplice = (xs: string[]): string[] =>
  xs.length > 0 && !xs.includes('$defaults') ? ['$defaults', ...xs] : xs;

function withPrivateTwins(
  paths: string[],
  darwin: NonNullable<Env['darwin']>
): string[] {
  const twins = paths
    .filter((p) => /^\/(tmp|var|etc)(\/|$)/.test(p))
    .map((p) => '/private' + p);
  const trimmed = (dir: string) => `/private${dir}`.replace(/\/$/, '');
  return sortedUnique([
    ...twins,
    ...paths,
    trimmed(darwin.userTempDir),
    trimmed(darwin.userCacheDir),
  ]);
}

export function buildSettings(
  sources: Source[],
  existing: JsonObject | null,
  env: Env
): JsonObject {
  let settings: JsonObject = {};
  let permissionScalars: JsonObject = {};
  let sandboxMerged: JsonObject = {};
  const permissions = {
    allow: [] as string[],
    ask: [] as string[],
    deny: [] as string[],
  };
  let hosts: string[] = [];
  let writePaths: string[] = [];
  const auto = {
    allow: [] as string[],
    soft_deny: [] as string[],
    hard_deny: [] as string[],
    environment: [] as string[],
  };

  for (const { kind, name, json } of sources) {
    const rules = CONTRIBUTES[kind];
    const where = `${kind} ${name}`;

    if (rules.settings) {
      const omit = new Set([...ALWAYS_NOT_SETTINGS, ...rules.notSettings]);
      const rest = Object.fromEntries(
        Object.entries(json).filter(([k]) => !omit.has(k))
      );
      settings = deepMerge(settings, rest);
    }

    if (rules.appendHooks && isObject(json.hooks)) {
      const hooks = isObject(settings.hooks) ? settings.hooks : {};
      for (const event of Object.keys(json.hooks).sort()) {
        const incoming = json.hooks[event];
        const merged = Array.isArray(hooks[event])
          ? [...(hooks[event] as Json[])]
          : [];
        for (const hook of Array.isArray(incoming) ? incoming : []) {
          if (!merged.some((h) => jsonEqual(h, hook))) merged.push(hook);
        }
        hooks[event] = merged;
      }
      settings = { ...settings, hooks };
    }

    const perm = isObject(json.permissions) ? json.permissions : {};
    permissions.allow.push(
      ...strings(perm.allow, `${where} permissions.allow`)
    );
    permissions.ask.push(...strings(perm.ask, `${where} permissions.ask`));
    permissions.deny.push(...strings(perm.deny, `${where} permissions.deny`));
    if (rules.permissionScalars) {
      const { allow: _a, ask: _k, deny: _d, ...scalars } = perm;
      permissionScalars = deepMerge(permissionScalars, scalars);
    }

    const sandbox = isObject(json.sandbox) ? json.sandbox : {};
    sandboxMerged = deepMerge(sandboxMerged, sandboxScalars(sandbox));
    const network = isObject(sandbox.network) ? sandbox.network : {};
    const filesystem = isObject(sandbox.filesystem) ? sandbox.filesystem : {};
    hosts.push(
      ...strings(
        network.allowedDomains,
        `${where} sandbox.network.allowedDomains`
      )
    );
    writePaths.push(
      ...strings(
        filesystem.allowWrite,
        `${where} sandbox.filesystem.allowWrite`
      )
    );

    const autoMode = isObject(json.autoMode) ? json.autoMode : {};
    for (const key of [...AUTO_LISTS, 'environment'] as const) {
      auto[key].push(...strings(autoMode[key], `${where} autoMode.${key}`));
    }
  }

  hosts = sortedUnique(hosts);
  writePaths = sortedUnique(writePaths);
  if (env.darwin) writePaths = withPrivateTwins(writePaths, env.darwin);

  const badHosts = hosts.filter((h) => !HOST_PATTERN.test(h));
  if (badHosts.length > 0) {
    throw new Error(
      `invalid sandbox.network.allowedDomains entries (bare hostnames only):\n${badHosts.map((h) => `    ${h}`).join('\n')}`
    );
  }

  // Order-sensitive: "$defaults" is a splice point and environment is a structured document,
  // so these dedupe keeping the first occurrence instead of sorting.
  const autoMode: JsonObject = {};
  for (const key of AUTO_LISTS) {
    const list = withDefaultsSplice(uniqueKeepFirst(auto[key]));
    if (list.length > 0) autoMode[key] = list;
  }
  const environment = regroupEnvironment(auto.environment);
  if (environment.length > 0) autoMode.environment = environment;

  let final: JsonObject = {
    ...settings,
    permissions: {
      ...permissionScalars,
      allow: sortedUnique(permissions.allow),
      ask: sortedUnique(permissions.ask),
      deny: sortedUnique(permissions.deny),
    },
    sandbox: {
      ...sandboxMerged,
      network: {
        ...(isObject(sandboxMerged.network) ? sandboxMerged.network : {}),
        allowedDomains: hosts,
      },
      filesystem: { allowWrite: writePaths },
    },
    ...(Object.keys(autoMode).length > 0 ? { autoMode } : {}),
  };

  const local: JsonObject = {};
  for (const key of LOCAL_ONLY_KEYS) {
    const value = existing?.[key];
    if (value !== undefined && value !== null && value !== false)
      local[key] = value;
  }
  final = deepMerge(final, local);

  if (isObject(final.env)) {
    final.env = Object.fromEntries(
      Object.entries(final.env).map(([k, v]) => [
        k,
        typeof v === 'string' && v.startsWith('~/') ? env.home + v.slice(1) : v,
      ])
    );
  }
  return final;
}

// Comments and trailing commas, string-aware so "a/**/b" and "http://x" survive.
export function parseJsonc(text: string): Json {
  let out = '';
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i]!;
    if (inString) {
      out += c;
      if (c === '\\' && i + 1 < text.length) out += text[++i];
      else if (c === '"') inString = false;
    } else if (c === '"') {
      inString = true;
      out += c;
    } else if (c === '/' && text[i + 1] === '/') {
      while (i < text.length && text[i] !== '\n') i++;
      i--;
    } else if (c === '/' && text[i + 1] === '*') {
      i += 2;
      while (i + 1 < text.length && !(text[i] === '*' && text[i + 1] === '/'))
        i++;
      i++;
    } else {
      out += c;
    }
  }
  return JSON.parse(
    out.replace(
      /("(?:[^"\\]|\\.)*")|,(\s*[}\]])/g,
      (_m, str, close) => str ?? close
    )
  );
}

function readJsonc(file: string): JsonObject {
  let parsed: Json;
  try {
    parsed = parseJsonc(readFileSync(file, 'utf8'));
  } catch (e) {
    throw new Error(`parsing ${file}: ${(e as Error).message}`);
  }
  if (!isObject(parsed))
    throw new Error(`${file}: expected a JSON object at the top level`);
  return parsed;
}

function main(): void {
  const repo = resolve(dirname(fileURLToPath(import.meta.url)), '..');
  const role = process.env.DOTPICKLES_ROLE || 'home';
  const home = homedir();
  const settingsFile = join(home, '.claude', 'settings.json');
  const overlayFile = join(
    process.env.XDG_CONFIG_HOME || join(home, '.config'),
    'dotpickles',
    'roles',
    `${role}.jsonc`
  );

  console.log('Generating settings.json...');

  const baseFile = join(repo, 'claude/roles/base.jsonc');
  if (!existsSync(baseFile)) throw new Error(`${baseFile} not found`);
  const sources: Source[] = [
    { kind: 'base', name: 'base', json: readJsonc(baseFile) },
  ];
  console.log('  + Loaded base role');

  const roleFile = join(repo, 'claude/roles', `${role}.jsonc`);
  let roleJson: JsonObject = {};
  if (role !== 'base' && !existsSync(roleFile)) {
    console.error(
      `  ⚠️  WARNING: role '${role}' has no role file (${roleFile}).`
    );
    console.error(
      '     No role-specific env (e.g. GIT_CONFIG_GLOBAL) or sandbox rules will apply.'
    );
    console.error(
      '     Check DOTPICKLES_ROLE and claude/roles/ for a name mismatch.'
    );
  } else if (role !== 'base') {
    roleJson = readJsonc(roleFile);
    sources.push({ kind: 'role', name: role, json: roleJson });
    console.log(`  + Loaded ${role} role`);
  }

  const stacksDir = join(repo, 'claude/stacks');
  for (const file of readdirSync(stacksDir)
    .filter((f) => f.endsWith('.jsonc'))
    .sort()) {
    const name = file.replace(/\.jsonc$/, '');
    sources.push({
      kind: 'stack',
      name,
      json: readJsonc(join(stacksDir, file)),
    });
    console.log(`  + Merged ${name} stack`);
  }

  // The overlay lives outside this public repo so it can name internal hosts and orgs (ADR 0056); it applies last.
  if (existsSync(overlayFile)) {
    sources.push({ kind: 'overlay', name: role, json: readJsonc(overlayFile) });
    console.log(`  + Loaded private overlay (${overlayFile})`);
  } else if (roleJson.requiresPrivateOverlay === true) {
    console.error(
      `  ⚠️  WARNING: role '${role}' declares requiresPrivateOverlay, but`
    );
    console.error(`     ${overlayFile} does not exist.`);
    console.error(
      "     Settings will generate with base.jsonc's placeholder autoMode"
    );
    console.error(
      "     environment ('Organization: None configured' and friends), which"
    );
    console.error(
      '     is wrong for this role. See doc/adr/0056-auto-mode-classifier-rules-in-role-sources.md'
    );
  }

  let existing: JsonObject | null = null;
  if (existsSync(settingsFile)) {
    try {
      const parsed = JSON.parse(readFileSync(settingsFile, 'utf8')) as Json;
      if (isObject(parsed)) existing = parsed;
    } catch {
      // An unreadable settings.json has no local-only keys to preserve; it is about to be replaced.
    }
  }

  const darwin =
    process.platform === 'darwin'
      ? {
          userTempDir: execFileSync('getconf', ['DARWIN_USER_TEMP_DIR'], {
            encoding: 'utf8',
          }).trim(),
          userCacheDir: execFileSync('getconf', ['DARWIN_USER_CACHE_DIR'], {
            encoding: 'utf8',
          }).trim(),
        }
      : null;

  const settings = buildSettings(sources, existing, { home, darwin });

  mkdirSync(dirname(settingsFile), { recursive: true });
  if (existing !== null && !existsSync(`${settingsFile}.backup`)) {
    copyFileSync(settingsFile, `${settingsFile}.backup`);
    console.log(`  ℹ Backed up existing settings to ${settingsFile}.backup`);
  }
  const temp = `${settingsFile}.tmp-${process.pid}`;
  writeFileSync(temp, JSON.stringify(settings, null, 2) + '\n');
  renameSync(temp, settingsFile);
  console.log('  ✓ Settings generated successfully');
}

if (
  process.argv[1] &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  try {
    main();
  } catch (e) {
    console.error(`Error: ${(e as Error).message}`);
    process.exit(1);
  }
}

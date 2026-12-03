#!/usr/bin/env node
import { createHash, createPrivateKey, createPublicKey, createSign } from 'node:crypto';
import { readFile, readdir, stat, writeFile } from 'node:fs/promises';
import { join, relative, resolve } from 'node:path';

function arg(name) { const i = process.argv.indexOf(name); return i >= 0 ? process.argv[i + 1] : null; }
const root = resolve(arg('--root') || '.');
const privateKeyPath = arg('--private-key');
const commit = arg('--commit');
if (!privateKeyPath || !/^[a-f0-9]{40}$/i.test(commit || '')) throw new Error('Usage: create-release-manifest.mjs --root <package> --private-key <pem> --commit <sha>');
const files = [];
async function walk(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    if (['.git', 'node_modules', 'data', 'updates', 'dist', 'bin', 'obj'].includes(entry.name)) continue;
    const full = join(directory, entry.name);
    if (entry.isDirectory()) await walk(full);
    else if (entry.isFile() && !['release-manifest.json', 'release-manifest.sig', 'release-public-key.pem', '.env', 'local-host.log'].includes(entry.name)) files.push(full);
  }
}
await walk(root);
const map = {};
for (const full of files.sort()) map[relative(root, full).replaceAll('\\', '/')] = createHash('sha256').update(await readFile(full)).digest('hex');
const manifest = JSON.stringify({ schemaVersion: 1, application: 'Buildbook', commit: commit.toLowerCase(), files: map }) + '\n';
const privateKey = createPrivateKey(await readFile(resolve(privateKeyPath)));
const signature = createSign('RSA-SHA256').update(manifest).end().sign(privateKey);
const publicKey = createPublicKey(privateKey).export({ type: 'spki', format: 'pem' });
await writeFile(join(root, 'release-manifest.json'), manifest);
await writeFile(join(root, 'release-manifest.sig'), signature);
await writeFile(join(root, 'release-public-key.pem'), publicKey);
console.log(JSON.stringify({ ok: true, commit, files: Object.keys(map).length }));

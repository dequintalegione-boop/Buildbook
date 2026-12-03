#!/usr/bin/env node
import { createHash, createPublicKey, createVerify } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { resolve, relative, join, isAbsolute } from 'node:path';

function arg(name) { const i = process.argv.indexOf(name); return i >= 0 ? process.argv[i + 1] : null; }
const root = arg('--root');
const manifestPath = arg('--manifest') || (root && join(root, 'release-manifest.json'));
const signaturePath = arg('--signature') || (root && join(root, 'release-manifest.sig'));
const publicKeyPath = arg('--public-key') || (root && join(root, 'release-public-key.pem'));
if (!root || !manifestPath || !signaturePath || !publicKeyPath) throw new Error('Package verification arguments are incomplete.');

const packageRoot = resolve(root);
const manifestBytes = await readFile(manifestPath);
const signature = await readFile(signaturePath);
const publicKey = createPublicKey(await readFile(publicKeyPath));
const fingerprint = createHash('sha256').update(publicKey.export({ type: 'spki', format: 'der' })).digest('hex');
if (fingerprint !== '529a642ca9a468317b0afc2f9f7de5d40e0f94e21b99c68dc1a4043847be0db5') {
  throw new Error('Release package signing key is not trusted.');
}
const verifier = createVerify('RSA-SHA256');
verifier.update(manifestBytes); verifier.end();
if (!verifier.verify(publicKey, signature)) throw new Error('Release manifest signature is invalid.');
const manifest = JSON.parse(manifestBytes.toString('utf8'));
if (manifest.schemaVersion !== 1 || manifest.application !== 'Buildbook' || typeof manifest.commit !== 'string' || !/^[a-f0-9]{40}$/i.test(manifest.commit)) throw new Error('Release manifest metadata is invalid.');
if (!manifest.files || typeof manifest.files !== 'object' || Array.isArray(manifest.files)) throw new Error('Release manifest file list is invalid.');
for (const [file, expected] of Object.entries(manifest.files)) {
  if (!file || isAbsolute(file) || file.includes('..') || file.includes('\\') || !/^[a-f0-9]{64}$/i.test(String(expected))) throw new Error('Release manifest contains an unsafe file entry.');
  const target = resolve(packageRoot, file);
  if (relative(packageRoot, target).startsWith('..')) throw new Error('Release manifest escapes package root.');
  const actual = createHash('sha256').update(await readFile(target)).digest('hex');
  if (actual.toLowerCase() !== String(expected).toLowerCase()) throw new Error('Release package hash mismatch: ' + file);
}
const metadata = new Set(['release-manifest.json', 'release-manifest.sig', 'release-public-key.pem']);
async function checkContents(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const target = join(directory, entry.name);
    const name = relative(packageRoot, target).replaceAll('\\', '/');
    if (entry.isDirectory()) await checkContents(target);
    else if (!entry.isFile() || (!metadata.has(name) && !Object.hasOwn(manifest.files, name))) {
      throw new Error('Unexpected release package entry: ' + name);
    }
  }
}
await checkContents(packageRoot);
process.stdout.write(JSON.stringify({ ok: true, application: manifest.application, commit: manifest.commit, files: Object.keys(manifest.files).length }));

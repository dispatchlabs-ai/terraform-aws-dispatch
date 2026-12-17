#!/usr/bin/env node
import { cp, mkdir, mkdtemp, rm } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { execFileSync } from 'node:child_process';

const destination = process.argv[2];
if (process.argv.length !== 3 || !destination || destination.startsWith('-')) {
  throw Error('Usage from an agent application: dispatch-build-cloud-web IMAGE:TAG');
}
const context = await mkdtemp(join(tmpdir(), 'cloud-web-'));
try {
  // Stage only the lockfile, trusted definitions and this adapter. Keep the
  // caller's state, Git history, host settings and credential files out.
  for (const file of ['package.json','package-lock.json']) await cp(file, join(context,file));
  const definitions = join(context,'definitions');
  await mkdir(definitions);
  for (const file of ['agents','skills','agent.md','agent.ts','avatar.png','avatar.jpg','avatar.jpeg','avatar.webp']) {
    if (existsSync(file)) await cp(file,join(definitions,file),{recursive:true,verbatimSymlinks:true});
  }
  await cp(join(import.meta.dirname,'Dockerfile'),join(context,'Dockerfile'));
  await mkdir(join(context,'web'));
  for (const file of ['serve.mjs','history.mjs','catalog.mjs','auth.mjs','versions.mjs']) {
    await cp(join(import.meta.dirname,file),join(context,'web',file));
  }
  execFileSync('docker', ['build','--platform','linux/arm64','-t',destination,context], {stdio:'inherit'});
} finally {
  await rm(context, {recursive:true,force:true});
}

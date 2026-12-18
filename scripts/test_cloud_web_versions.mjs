import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';

// Inspect the builder's package check without loading the application or a database.
const guard = new URL('../modules/cloud-web/image/versions.mjs', import.meta.url);
test('cloud-web accepts reviewed sets and rejects mixed or unreviewed packages', t => {
  const root = mkdtempSync(join(tmpdir(), 'reader-versions-'));
  t.after(() => rmSync(root, {recursive:true, force:true}));
  const packages = ['web', 'runner', 'postgres', 'backend'];
  function check(web, runner = web) {
    for (const name of packages) {
      const dir = join(root, 'node_modules/@dispatch', name);
      mkdirSync(dir, {recursive:true});
      writeFileSync(join(dir,'package.json'), JSON.stringify({version:name === 'runner' ? runner : web}));
    }
    // Use the production check in isolation; no Dispatch installation required.
    return spawnSync(process.execPath, ['--input-type=module', '-e',
      `import { checkReaderVersions } from ${JSON.stringify(guard.href)}; checkReaderVersions()`],
      {cwd:root,encoding:'utf8'});
  }
  for (const version of ['0.74.0','0.74.1','0.74.2','0.74.3','0.75.0','0.76.1','0.77.1','0.78.0','0.79.0','0.80.1','0.80.2','0.82.0']) {
    const result = check(version);
    assert.equal(result.status, 0, result.stderr);
  }
  for (const result of [check('0.74.2','0.74.1'),check('0.74.3','0.74.2'),check('0.74.4'),check('0.75.0','0.74.1'),check('0.75.1'),check('0.76.1','0.75.0'),check('0.76.0'),check('0.76.2'),check('0.77.1','0.76.1'),check('0.78.0','0.77.1'),check('0.77.2'),check('0.78.1'),check('0.79.0','0.78.0'),check('0.79.1'),check('0.80.1','0.79.0'),check('0.80.2','0.80.1'),check('0.80.3'),check('0.82.0','0.80.2'),check('0.82.1'),check('0.74.1-rc')]) {
    assert.equal(result.status, 1);
    assert.match(result.stderr, /Unsupported Dispatch reader package/);
  }
});

test('a restrictive build umask cannot hide the adapter from the image user', () => {
  const recipe = readFileSync(new URL('./Dockerfile', guard), 'utf8');
  const user = recipe.match(/^USER (\d+:\d+)$/m)?.[1];
  assert.equal(user, '1000:1000');
  const copy = recipe.split('\n').find(line => line.startsWith(`COPY --chown=${user} --chmod=0400 `));
  for (const file of ['auth', 'history', 'serve', 'versions']) assert.ok(copy?.includes(`web/${file}.mjs `));
});

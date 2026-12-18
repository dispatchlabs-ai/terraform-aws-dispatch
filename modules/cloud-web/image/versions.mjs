import { readFileSync } from 'node:fs';

// The reader imports a specific Web entry point and projects the cloud store directly.
export function checkReaderVersions() {
  let release;
  for (const pkg of ['web', 'runner', 'postgres', 'backend']) {
    const {version} = JSON.parse(readFileSync(`node_modules/@dispatch/${pkg}/package.json`, 'utf8'));
    release ??= version;
    if (version !== release || !['0.74.0', '0.74.1', '0.74.2', '0.74.3', '0.75.0', '0.76.1', '0.77.1', '0.78.0', '0.79.0', '0.80.1', '0.80.2', '0.82.0'].includes(version))
      throw Error(`Unsupported Dispatch reader package: @dispatch/${pkg} ${version}`);
  }
}

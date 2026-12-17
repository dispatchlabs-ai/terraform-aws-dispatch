// Dispatch Web has separate host and central runtimes. Supply the cloud reader
// only to its entry point, preserving the published HTTP server and UI assets.
import { registerHooks } from 'node:module';
import { checkReaderVersions } from './versions.mjs';
process.env.DISPATCH_AUTH_MODULE = new URL('./auth.mjs', import.meta.url).pathname;
const release = new URL(import.meta.resolve('@dispatch/web/package.json'));
const main = new URL('./dist/server/server/main.js', release);
checkReaderVersions();
if (!process.env.DISPATCH_ORIGIN ||
    process.env.DISPATCH_CENTRAL_CONFIG || process.argv.length !== 2) {
  throw Error('Expected the pinned hosted Dispatch Web reader');
}
const adapter = new URL('./history.mjs', import.meta.url);
const hooks = registerHooks({
  resolve(specifier, context, next) {
    if (context.parentURL === main.href && specifier === '@dispatch/backend')
      return {url: adapter.href, shortCircuit: true};
    return next(specifier, context);
  }
});
await import(main.href);
hooks.deregister();

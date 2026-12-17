import { readFile, writeFile } from 'node:fs/promises';
import { catalog, loadAgent } from '@dispatch/runner';

// Use the same loader and artwork precedence as a normal host. Only display
// metadata crosses the build-stage boundary, never an executable definition.
export async function webCatalog(root) {
  const agents = [], schedules = [];
  for (const {id, runnable} of await catalog(root)) {
    if (!runnable) continue;
    const agent = await loadAgent(root, id);
    const {description, avatar} = agent;
    agents.push({id, description, avatar});
    for (const schedule of agent.schedules ?? []) {
      const {id: scheduleId, cron, timezone} = schedule;
      schedules.push({agent: id, id: scheduleId, cron, timezone,
        kind: 'command' in schedule ? 'command' : 'prompt'});
    }
  }
  if (!agents.length) throw Error('No runnable Dispatch definitions found');
  return {agents, schedules};
}

if (import.meta.main) {
  for (const pkg of ['web', 'runner', 'postgres', 'backend']) {
    const spec = JSON.parse(await readFile('node_modules/@dispatch/' + pkg + '/package.json'));
    if (spec.version !== '0.73.1') throw Error('Expected @dispatch/' + pkg + ' 0.73.1');
  }
  const result = await webCatalog(process.cwd());
  await writeFile(new URL('catalog.json', import.meta.url), JSON.stringify(result));
  console.log('Catalog:', result.agents.length, 'agents,',
    result.agents.filter(a => a.avatar).length, 'avatars,', result.schedules.length, 'schedules');
}

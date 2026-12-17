import { readFileSync } from 'node:fs';
import { apply } from '@earendil-works/chord/delta';
import { BACKGROUND_CONTEXT as context } from '@earendil-works/chord/context';
import { PostgresStorage, PostgresReadPool, getPostgresArtifact } from '@dispatch/postgres';
import { projectChatMessages, projectChatTools, projectChatTurns } from '@dispatch/runner';
export { AdmissionError, withConversationTitles } from '@dispatch/backend';

const root = 1;
const capabilities = { create: false, attachments: false, artifacts: true };

const key = (store, conversation) => store + ':' + conversation;

// Keep only the sidebar metadata in memory. Read document tails and task state
// only for new/changed stores. Never fetch conversation bodies for the sidebar.
const metadata = `SELECT store_id, next_seq FROM dispatch_pi.durable_metadata
  WHERE store_id ~ $1`;
// Titles are mutable in the agent index. The per-chat identity document
// supplies source/origin but does not contain a title or timestamp.
const titles = `SELECT d.store_id, array_agg(r.content ORDER BY r.seq) AS revisions
  FROM dispatch_pi.documents d JOIN dispatch_pi.document_revisions r
    ON r.store_id=d.store_id AND r.document_id=d.id
  WHERE d.store_id = ANY($1::text[]) AND d.kind='"dispatch.chats"' AND d.retired_at IS NULL
    AND r.seq >= (SELECT max(b.seq) FROM dispatch_pi.document_revisions b
      WHERE b.store_id=d.store_id AND b.document_id=d.id AND b.kind='base')
  GROUP BY d.store_id,d.id`;
const details = `SELECT c.store_id, c.id, c.owner_conversation_id,
  last_input.status AS submission, active.working, active.waiting, doc.revisions
  FROM dispatch_pi.conversations c
  LEFT JOIN LATERAL (
    SELECT s.status FROM dispatch_pi.submissions s
    WHERE s.store_id = c.store_id AND s.conversation_id = c.id ORDER BY s.id DESC LIMIT 1
  ) last_input ON TRUE
  LEFT JOIN LATERAL (
    SELECT bool_or(t.status IN ('running','pending','completing')) AS working,
      bool_or(t.status IN ('waiting','sleeping')) AS waiting
    FROM dispatch_pi.tasks t
    WHERE t.store_id = c.store_id AND t.conversation_id = c.id AND t.status <> 'terminal'
  ) active ON TRUE
  LEFT JOIN LATERAL (
    SELECT array_agg(r.content ORDER BY r.seq) AS revisions
    FROM dispatch_pi.documents d JOIN dispatch_pi.document_revisions r
      ON r.store_id=d.store_id AND r.document_id=d.id
    WHERE d.store_id=c.store_id AND d.kind='"dispatch.chat"' AND d.retired_at IS NULL
      AND r.seq >= (SELECT max(b.seq) FROM dispatch_pi.document_revisions b
        WHERE b.store_id=d.store_id AND b.document_id=d.id AND b.kind='base')
  ) doc ON c.id = 1
  WHERE c.store_id = ANY($1::text[])
    AND (c.id <> 1 OR c.store_id LIKE '%:chat:%')`;

function documentValue(revisions) {
  const [base, ...tail] = revisions.map(r => JSON.parse(r));
  return tail.reduce((doc, delta) => apply(doc, delta), base);
}

function withTitle(item, stores) {
  const [base, number] = item.store.split(':chat:');
  const saved = stores.get(base)?.titles?.[item.chat.agent + ':' + number];
  if (!saved) return item;
  const {chat} = item;
  return {...item, chat: {...chat,
    title: chat.conversationId === root && saved.title ? saved.title : chat.title,
    createdAt: saved.createdAt || chat.createdAt,
  }};
}

function indexRows(rows, label) {
  const saved = new Map();
  for (const row of rows) {
    if (!row.revisions?.length) continue;
    saved.set(row.store_id, documentValue(row.revisions));
  }
  return rows.map(row => {
    const {store_id: store, id, owner_conversation_id: owner, submission} = row;
    const [session, agent] = store.split(':');
    const doc = saved.get(store);
    const source = doc?.source || 'native';
    const activity = row.working ? 'working' : row.waiting ? 'waiting'
      : ['queued','placed'].includes(submission) ? 'working'
      : submission === 'unanswered' ? 'unanswered' : 'idle';
    const chat = {
      id: key(store, id), agent, conversationId: id, session,
      title: id === root && doc?.title ? doc.title : 'Native conversation ' + id,
      source, transport: source, sourceLabel: label, createdAt: doc?.createdAt || '',
      ...(id === root && typeof doc?.origin?.schedule === 'string' ? {scheduleId:doc.origin.schedule} : {}),
      activity, addressable: false, capabilities,
      ...(owner && (owner !== root || store.includes(':chat:')) ? {parentId: key(store, owner)} : {}),
    };
    return {store, chat, origin: id === root ? doc?.origin : undefined};
  });
}

async function pages(read) {
  const result = [];
  let cursor;
  do {
    const page = await read(cursor);
    result.push(...page.items);
    cursor = page.next;
  } while (cursor);
  return result;
}

export async function history(options, { namespace, label, agents: catalog, schedules: definitions }, ttl = 3500) {
  if (!namespace || !/^[a-zA-Z0-9-]+$/.test(namespace) || !label?.trim()) {
    throw Error('Expected a store namespace and display label');
  }
  const sources = [{id: namespace, label, issues: []}];
  const descriptions = new Map(catalog.map(({id, description}) => [id, description]));
  const pool = new PostgresReadPool(options, 2);
  let stores = new Map(), index, expires = 0, refresh;
  async function update() {
    const next = await pool.withReadSnapshot(async db => {
      const {rows} = await db.query(metadata, ['^' + namespace + '-t-[0-9a-f]{16}:']);
      const result = new Map(), changed = [];
      for (const {store_id: store, next_seq: seq} of rows) {
        const previous = stores.get(store);
        if (previous?.seq === seq) result.set(store, previous);
        else {
          changed.push(store);
          result.set(store, {seq, items: []});
        }
      }
      if (!changed.length && result.size === stores.size && index) return stores;
      if (changed.length) {
        const bases = changed.filter(store => !store.includes(':chat:'));
        if (bases.length) {
          for (const row of (await db.query(titles, [bases])).rows) {
            result.get(row.store_id).titles = documentValue(row.revisions).byId;
          }
        }
        const items = indexRows((await db.query(details, [changed])).rows, label);
        for (const item of items) result.get(item.store).items.push(item);
      }
      return result;
    });
    if (next !== stores) {
      const items = [...next.values()].flatMap(value => value.items)
        .map(item => withTitle(item, next))
        .sort((a,b) => b.chat.createdAt.localeCompare(a.chat.createdAt));
      const agents = [...new Set([...descriptions.keys(), ...items.map(i => i.chat.agent)])]
        .map(id => ({id, description: descriptions.get(id) || id, capabilities}));
      index = {byId: new Map(items.map(i => [i.chat.id, i])),
        summary: {agents, sources, chats: items.map(i => i.chat)}};
      stores = next;
    }
    expires = Date.now() + ttl;
    return index;
  }
  async function current() {
    if (index && Date.now() < expires) return index;
    return refresh ??= update().catch(error => {
      console.error('Sidebar read failed', error.code || error.name);
      throw error;
    }).finally(() => { refresh = undefined; });
  }
  async function requireItem(id) {
    const item = (await current()).byId.get(id);
    if (!item) throw Error('Unknown session');
    return item;
  }
  async function snapshot(id) {
    const {store, chat} = await requireItem(id);
    const conversationId = chat.conversationId;
    return PostgresStorage.readSnapshot({...options, storeId: store}, async db => {
      const entries = await pages(cursor => db.scanEntries({conversationId, order: 'ascending'}, 250, cursor, context));
      const turns = projectChatTurns(await pages(cursor => db.scanSubmissions({conversationId}, 250, cursor, context)));
      const tasks = await pages(cursor => db.scanTasks({conversationId, kind: 'pi.tool'}, 250, cursor, context));
      return {chat, messages: projectChatMessages('dispatch', entries), turns,
        toolCalls: projectChatTools(entries, undefined, tasks),
        activity: chat.activity, running: chat.activity === 'working',
        queued: turns.filter(t => t.status === 'queued').length, partial: '', tools: [],
        error: null, demo: false, background: false, readOnly: 'internal',
        readOnlyReason: 'Read-only ' + label + ' session'};
    });
  }
  async function watch(id, listener) {
    const {store} = await requireItem(id);
    let seq, timer, stopped = false;
    const {promise: closed, resolve} = Promise.withResolvers();
    function stop() { stopped = true; clearTimeout(timer); resolve(); }
    async function tick() {
      const revision = await pool.withReadSnapshot(async db => (await db.query(
        'SELECT next_seq FROM dispatch_pi.durable_metadata WHERE store_id=$1', [store])).rows[0]?.next_seq);
      if (!revision) return stop();
      if (!stopped && revision !== seq) {
        if (revision !== stores.get(store)?.seq) expires = 0;
        const value = await snapshot(id);
        if (!stopped) await listener(value);
        seq = revision;
      }
      if (!stopped) timer = setTimeout(() => tick().catch(stop), 1800);
    }
    await tick();
    return {closed, stop: async () => stop()};
  }
  async function schedules(user, query) {
    const details = query && user?.handle && (process.env.WEB_SCHEDULE_VIEWERS || '').split(',').includes(user.handle);
    const {byId} = await current();
    const rows = await pool.withReadSnapshot(async db => (await db.query(`SELECT agent_id, schedule_id,
      next_at, last_run_at, last_status, active_run_key FROM dispatch_cloud.schedules`)).rows);
    return definitions.filter(d => (!query || (d.agent === query.agent && d.id === query.id))
      && rows.some(r => r.agent_id === d.agent && r.schedule_id === d.id)).map(d => {
      const s = rows.find(r => r.agent_id === d.agent && r.schedule_id === d.id);
      // The coordinator records completion time. Fresh runs retain their scheduled time.
      const at = s?.active_run_key ? Number(s.active_run_key.split(':').at(-1)) : s?.last_run_at;
      const run = at && [...byId.values()].find(i => i.chat.agent === d.agent &&
        i.origin?.schedule === d.id && (s.active_run_key
          ? i.origin.scheduledAt === at : i.origin.scheduledAt <= at));
      const status = s?.active_run_key ? 'running' : s?.last_status === 'ok' ? 'completed'
        : s?.last_status === 'error' ? 'failed' : 'unknown';
      const {definition, ...summary} = d;
      return {...summary, ...(details && definition ? {definition} : {}), status: s?.next_at ? 'enabled' : 'paused', nextAt: s?.next_at ?? null,
        last: at ? {at, status, ...(run ? {chatId: run.chat.id} : {})} : null};
    });
  }
  const {summary} = await current();
  return {
    stateRoot: label, usersConfigured: true,
    whoami: async user => ({id: user.handle, name: user.handle, role: 'user'}),
    avatars: async () => catalog.flatMap(({id, avatar}) => avatar ? [{id, ...avatar}] : []),
    catalog: async () => (await current()).summary.agents,
    summary: async () => (await current()).summary,
    service: {
      agents: summary.agents, sources: async () => sources,
      list: async () => (await current()).summary.chats,
      has: async id => (await current()).byId.has(id),
      artifact: async (id, artifactId) => {
        const item = await requireItem(id);
        return getPostgresArtifact(options, item.store, item.chat.conversationId, artifactId);
      }
    },
    presentation: {snapshot, watch}, schedules, close: () => pool.close(),
  };
}

export async function openRuntime() {
  const {DATABASE_HOST, DATABASE_NAME, DATABASE_CA_FILE, WEB_DB_PASSWORD} = process.env;
  if (!DATABASE_HOST || !DATABASE_NAME || !WEB_DB_PASSWORD) throw Error('Missing reader configuration');
  const url = new URL('postgresql://dispatch_web_reader@' + DATABASE_HOST + '/' + DATABASE_NAME);
  url.password = WEB_DB_PASSWORD;
  const options = {connectionString: url.href, ca: readFileSync(DATABASE_CA_FILE, 'utf8')};
  const probe = new PostgresReadPool(options, 1);
  try {
    await probe.withReadSnapshot(async db => {
      const {rows} = await db.query(`SELECT
        current_setting('default_transaction_read_only') AS mode,
        EXISTS (SELECT FROM pg_tables WHERE schemaname IN ('dispatch_pi','dispatch_cloud')
          AND has_table_privilege(current_user, format('%I.%I',schemaname,tablename),
                                  'INSERT,UPDATE,DELETE,TRUNCATE')) AS writable`);
      if (rows[0].mode !== 'on' || rows[0].writable) throw Error('Unsafe database reader privileges');
    });
  } finally {
    await probe.close();
  }
  const runtime = await history(options, {
    ...JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url))),
    namespace: process.env.DISPATCH_STORE_NAMESPACE,
    label: process.env.DISPATCH_SOURCE_LABEL,
  });
  const {chats} = await runtime.summary();
  console.log('Indexed sessions', chats.length, 'scheduled', chats.filter(c => c.source === 'schedule').length,
    'dated', chats.filter(c => c.createdAt).length, 'avatars', (await runtime.avatars()).length);
  return runtime;
}

// The part of Cloudflare's API that the setup guide uses. It really runs the
// service that is uploaded: at `/v1/…`, with Node's own SQLite.
import { mkdtempSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';

const KEY = 'test-key-for-the-fake-cloudflare';
const databases = []; // { uuid, name, sqlite }
let subdomain = null;
let worker = null;
let enabled = false;
let uploads = 0;

class Refused extends Error {
  constructor(status, code, message) {
    super(message);
    Object.assign(this, { status, code });
  }
}

function binding(sqlite) {
  const prepare = (sql, values = []) => ({
    bind: (...bound) => prepare(sql, bound),
    all: async () => ({ results: sqlite.prepare(sql).all(...values) }),
    run: async () => ({ results: sqlite.prepare(sql).all(...values) }),
  });
  return {
    prepare: (sql) => prepare(sql),
    batch: async (statements) => {
      const results = [];
      for (const statement of statements) results.push(await statement.run());
      return results;
    },
  };
}

async function api(request, path) {
  if (request.headers.get('authorization') !== `Bearer ${KEY}`) {
    throw new Refused(400, 6003, 'Invalid request headers');
  }
  const { method } = request;
  if (path === '/accounts') return [{ id: 'acc', name: 'Test account' }];
  if (!path.startsWith('/accounts/acc/')) throw new Refused(403, 10000, 'Authentication error');
  const rest = path.slice('/accounts/acc'.length);
  if (rest === '/d1/database' && method === 'GET') {
    return databases.map(({ uuid, name }) => ({ uuid, name }));
  }
  if (rest === '/d1/database') {
    const { name } = await request.json();
    if (databases.some((d) => d.name === name)) throw new Refused(400, 7502, 'exists');
    const made = { uuid: `db-${databases.length}`, name, sqlite: new DatabaseSync(':memory:') };
    databases.push(made);
    return { uuid: made.uuid, name };
  }
  const query = rest.match(/^\/d1\/database\/([^/]+)\/query$/);
  if (query) {
    const { sql, params } = await request.json();
    const { sqlite } = databases.find((d) => d.uuid === query[1]);
    if (params) sqlite.prepare(sql).run(...params);
    else sqlite.exec(sql);
    return [];
  }
  if (rest === '/workers/scripts/my-collection-sync' && method === 'PUT') {
    const form = await request.formData();
    const metadata = JSON.parse(form.get('metadata'));
    const folder = mkdtempSync(join(tmpdir(), 'fake-cloudflare-'));
    writeFileSync(join(folder, 'package.json'), '{"type":"module"}');
    for (const [name, file] of form) {
      if (name === 'metadata') continue;
      if (file.type !== 'application/javascript+module') throw new Refused(400, 10021, file.type);
      writeFileSync(join(folder, file.name), await file.text());
    }
    const module = await import(pathToFileURL(join(folder, metadata.main_module)));
    const env = {};
    for (const { type, name, database_id } of metadata.bindings) {
      if (type !== 'd1') throw new Refused(400, 10021, type);
      env[name] = binding(databases.find((d) => d.uuid === database_id).sqlite);
    }
    worker = (r) => module.default.fetch(r, env);
    uploads++;
    return {};
  }
  if (rest === '/workers/scripts/my-collection-sync/subdomain') {
    ({ enabled } = await request.json());
    return { enabled };
  }
  if (rest === '/workers/subdomain' && method === 'GET') {
    if (!subdomain) throw new Refused(404, 10007, 'no subdomain');
    return { subdomain };
  }
  if (rest === '/workers/subdomain') {
    ({ subdomain } = await request.json());
    return { subdomain };
  }
  throw new Refused(404, 7003, `No route for ${method} ${rest}`);
}

const server = createServer(async (incoming, outgoing) => {
  const chunks = [];
  for await (const chunk of incoming) chunks.push(chunk);
  const url = new URL(`http://${incoming.headers.host}${incoming.url}`);
  const live = url.pathname.startsWith('/v1/');
  const request = new Request(url, {
    method: incoming.method,
    headers: incoming.headers,
    body: chunks.length ? Buffer.concat(chunks) : undefined,
  });
  let response;
  if (url.pathname === '/state') {
    response = Response.json({ databases: databases.length, subdomain, uploads });
  } else if (live) {
    response = worker && enabled ? await worker(request) : new Response('error', { status: 404 });
  } else {
    try {
      const result = await api(request, url.pathname.replace('/client/v4', ''));
      response = Response.json({ success: true, errors: [], result });
    } catch (error) {
      response = Response.json(
        { success: false, errors: [{ code: error.code, message: error.message }], result: null },
        { status: error.status ?? 500 },
      );
    }
  }
  outgoing.writeHead(response.status, Object.fromEntries(response.headers));
  outgoing.end(Buffer.from(await response.arrayBuffer()));
});
server.listen(0, '127.0.0.1', () => console.log(`READY http://127.0.0.1:${server.address().port}`));

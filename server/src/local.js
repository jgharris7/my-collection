// Runs the service on this computer with Node's own SQLite: for tests, and to
// show that it does not depend on Cloudflare.
//
//     node src/local.js --port 8787 --database sync.db
//
// Prints a pairing code at the start, and another for each line typed.
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { createCode, handle } from './service.js';

const schema = fileURLToPath(new URL('../schema.sql', import.meta.url));

/** A database with the part of D1's interface that the service uses. */
export function openDatabase(path = ':memory:') {
  const sqlite = new DatabaseSync(path);
  sqlite.exec(readFileSync(schema, 'utf8'));
  const prepare = (sql, values = []) => ({
    bind: (...bound) => prepare(sql, bound),
    run: () => ({ results: sqlite.prepare(sql).all(...values) }),
    all: async function () {
      return this.run();
    },
  });
  return {
    prepare: (sql) => prepare(sql),
    batch: async (statements) => {
      sqlite.exec('BEGIN IMMEDIATE');
      try {
        const results = statements.map((statement) => statement.run());
        sqlite.exec('COMMIT');
        return results;
      } catch (error) {
        sqlite.exec('ROLLBACK');
        throw error;
      }
    },
    close: () => sqlite.close(),
  };
}

export function serve(db, port) {
  const server = createServer(async (incoming, outgoing) => {
    const chunks = [];
    for await (const chunk of incoming) chunks.push(chunk);
    const response = await handle(
      new Request(`http://${incoming.headers.host}${incoming.url}`, {
        method: incoming.method,
        headers: incoming.headers,
        body: chunks.length ? Buffer.concat(chunks) : undefined,
      }),
      db,
    );
    outgoing.writeHead(response.status, Object.fromEntries(response.headers));
    outgoing.end(Buffer.from(await response.arrayBuffer()));
  });
  // Only programs on this computer can reach it.
  return new Promise((resolve) => server.listen(port, '127.0.0.1', () => resolve(server)));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const option = (name, fallback) => {
    const index = process.argv.indexOf(`--${name}`);
    return index < 0 ? fallback : process.argv[index + 1];
  };
  const db = openDatabase(option('database', ':memory:'));
  const server = await serve(db, Number(option('port', '8787')));
  const printCode = async () => console.log(`CODE ${(await createCode(db)).code}`);
  console.log(`READY http://127.0.0.1:${server.address().port}`);
  await printCode();
  process.stdin.on('data', printCode);
}

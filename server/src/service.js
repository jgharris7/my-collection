// The sync service. It uses only standard web objects and a database with
// Cloudflare D1's interface (prepare, bind, all, batch), so it can be moved to
// another host: see local.js. A batch is one transaction.

export const PROTOCOL = 1;
export const PAGE = 500;
export const MAX_RECORDS = 250;
const CODE_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // 32: no I, O, 0, 1
const CODE_SECONDS = 10 * 60;
const DAY = 24 * 60 * 60;

// Devices send a key, never a cookie, so other web pages gain nothing here.
const HEADERS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, content-type, x-protocol',
  'access-control-allow-methods': 'GET, POST, DELETE',
  'access-control-max-age': '86400',
  'cache-control': 'no-store',
};

class Refusal extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const reply = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...HEADERS, 'content-type': 'application/json' },
  });

const hex = (bytes) =>
  [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');

export const hash = async (text) =>
  hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));

const randomHex = (length) => hex(crypto.getRandomValues(new Uint8Array(length)));

export const newCode = () => {
  const letters = [...crypto.getRandomValues(new Uint8Array(8))].map(
    (b) => CODE_LETTERS[b % 32],
  );
  return `${letters.slice(0, 4).join('')}-${letters.slice(4).join('')}`;
};

// Typed by hand: ignore case, spaces and dashes.
export const normalCode = (code) => String(code).toUpperCase().replace(/[^A-Z0-9]/g, '');

const all = async (statement) => (await statement.all()).results;
const now = () => Math.floor(Date.now() / 1000);

export async function handle(request, db) {
  try {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: HEADERS });
    }
    return reply(await route(request, db));
  } catch (error) {
    if (error instanceof Refusal) {
      return reply({ error: error.code, message: error.message }, error.status);
    }
    console.error(error);
    return reply({ error: 'failed', message: 'The sync service failed.' }, 500);
  }
}

async function route(request, db) {
  const url = new URL(request.url);
  const call = `${request.method} ${url.pathname}`;
  if (Number(request.headers.get('x-protocol')) !== PROTOCOL) {
    throw new Refusal(
      426,
      'protocol',
      'This version of My Collection does not match the sync service. ' +
        'Update the app on this device, or the service.',
    );
  }
  if (call === 'POST /v1/pair') return pair(await body(request), db);

  const device = await signIn(request, db);
  switch (call) {
    case 'POST /v1/start':
      return start(device, db);
    case 'GET /v1/changes':
      return changes(url, db);
    case 'POST /v1/changes':
      return accept(await body(request), db);
    case 'POST /v1/codes':
      return createCode(db);
    case 'GET /v1/devices':
      return devices(device, db);
  }
  if (request.method === 'DELETE' && url.pathname.startsWith('/v1/devices/')) {
    return cancelDevice(url.pathname.slice('/v1/devices/'.length), db);
  }
  throw new Refusal(404, 'unknown', 'There is nothing at this address.');
}

async function body(request) {
  try {
    const value = await request.json();
    if (value && typeof value === 'object') return value;
  } catch {
    // Refused below.
  }
  throw new Refusal(400, 'invalid', 'The request could not be read.');
}

// ---- Devices ---------------------------------------------------------------

async function signIn(request, db) {
  const key = (request.headers.get('authorization') ?? '').replace(/^Bearer /, '');
  const [device] = key
    ? await all(
        db.prepare('SELECT id, last_seen FROM device WHERE key_hash = ?').bind(await hash(key)),
      )
    : [];
  if (!device) {
    throw new Refusal(401, 'unpaired', 'This device is not paired with the collection.');
  }
  if (now() - device.last_seen > DAY) {
    await all(db.prepare('UPDATE device SET last_seen = ? WHERE id = ?').bind(now(), device.id));
  }
  return device;
}

async function pair({ code, name }, db) {
  // Deleting it makes sure that a code works only once. With 2^40 codes, valid
  // for minutes, guessing one is hopeless.
  const used = await all(
    db
      .prepare('DELETE FROM pairing WHERE code_hash = ? AND expires > ? RETURNING expires')
      .bind(await hash(normalCode(code)), now()),
  );
  if (used.length === 0) {
    throw new Refusal(403, 'code', 'This pairing code is wrong, used or too old.');
  }
  const id = randomHex(8);
  const key = randomHex(32);
  await all(
    db
      .prepare('INSERT INTO device (id, name, key_hash, created, last_seen) VALUES (?, ?, ?, ?, ?)')
      .bind(id, String(name ?? '').trim().slice(0, 60) || 'Device', await hash(key), now(), now()),
  );
  const [state] = await all(db.prepare('SELECT collection_id, started_by FROM state'));
  return { key, device: id, collection: state.collection_id, empty: state.started_by === null };
}

// Only one device may upload the first collection: two different ones would mix.
async function start(device, db) {
  await all(
    db.prepare('UPDATE state SET started_by = ? WHERE started_by IS NULL').bind(device.id),
  );
  const [state] = await all(db.prepare('SELECT started_by FROM state'));
  if (state.started_by !== device.id) {
    throw new Refusal(409, 'started', 'Another device has already uploaded a collection.');
  }
  return {};
}

export async function createCode(db) {
  const code = newCode();
  await db.batch([
    db.prepare('DELETE FROM pairing WHERE expires <= ?').bind(now()),
    db
      .prepare('INSERT INTO pairing (code_hash, expires) VALUES (?, ?)')
      .bind(await hash(normalCode(code)), now() + CODE_SECONDS),
  ]);
  return { code, minutes: CODE_SECONDS / 60 };
}

const devices = async (device, db) => ({
  devices: (
    await all(db.prepare('SELECT id, name, created, last_seen FROM device ORDER BY created, name'))
  ).map((row) => ({ ...row, current: row.id === device.id })),
});

async function cancelDevice(id, db) {
  await all(db.prepare('DELETE FROM device WHERE id = ?').bind(id));
  return {};
}

// ---- Changes ---------------------------------------------------------------

async function changes(url, db) {
  const after = Number(url.searchParams.get('after'));
  if (!Number.isInteger(after) || after < 0) {
    throw new Refusal(400, 'invalid', 'The request could not be read.');
  }
  // Read first: a change made in between is then sent again, never missed.
  const [state] = await all(db.prepare('SELECT version, last_number FROM state'));
  const records =
    after >= state.version
      ? []
      : await all(
          db
            .prepare(
              'SELECT id, kind, version, deleted, number, data FROM record ' +
                'WHERE version > ? ORDER BY version LIMIT ?',
            )
            .bind(after, PAGE),
        );
  const more = records.length === PAGE;
  return {
    records,
    version: more ? records.at(-1).version : Math.max(state.version, records.at(-1)?.version ?? 0),
    more,
    lastNumber: state.last_number,
    // Tells a device if the online collection was replaced or went back in time.
    behind: after > state.version,
  };
}

function check(records) {
  const valid =
    Array.isArray(records) &&
    records.length > 0 &&
    records.length <= MAX_RECORDS &&
    new Set(records.map((r) => r?.id)).size === records.length &&
    records.every(
      (r) =>
        typeof r.id === 'string' &&
        r.id.length > 0 &&
        r.id.length <= 200 &&
        typeof r.kind === 'string' &&
        Number.isInteger(r.base) &&
        (r.deleted === 0 || r.deleted === 1) &&
        (r.number === null || Number.isInteger(r.number)) &&
        (r.code === null || typeof r.code === 'string') &&
        typeof r.data === 'string',
    );
  if (!valid) throw new Refusal(400, 'invalid', 'The changes could not be read.');
}

// Stores the changes that are based on the latest version, and refuses the
// others: that device must first fetch what changed. Nothing is overwritten.
async function accept({ records, lastNumber }, db) {
  check(records);
  const sent = JSON.stringify(records);
  const [current, holders] = await db.batch([
    db
      .prepare(
        'SELECT id, version FROM record WHERE id IN ' +
          "(SELECT json_extract(value, '$.id') FROM json_each(?))",
      )
      .bind(sent),
    // Who has the sequence numbers and specimen numbers now.
    db
      .prepare(
        "SELECT r.id, r.code, r.number, json_extract(j.value, '$.id') AS wanted_by, " +
          "r.number IS json_extract(j.value, '$.number') AS same_number " +
          "FROM json_each(?) j JOIN record r ON r.number = json_extract(j.value, '$.number') " +
          "WHERE r.id <> json_extract(j.value, '$.id') " +
          'UNION ALL ' +
          "SELECT r.id, r.code, r.number, json_extract(j.value, '$.id'), 0 " +
          "FROM json_each(?) j JOIN record r ON r.code = json_extract(j.value, '$.code') " +
          "WHERE r.id <> json_extract(j.value, '$.id')",
      )
      .bind(sent, sent),
  ]);
  const versions = new Map(current.results.map((row) => [row.id, row.version]));
  const rejected = new Map();
  for (const record of records) {
    const version = versions.get(record.id);
    if (version !== undefined && version !== record.base) rejected.set(record.id, { reason: 'stale' });
  }
  const sentIds = new Set(records.map((record) => record.id));
  // Specimens may exchange numbers in one go, but only if all can be stored.
  let swaps;
  let refused;
  do {
    refused = rejected.size;
    swaps = false;
    for (const holder of holders.results) {
      if (rejected.has(holder.wanted_by)) continue;
      if (!holder.same_number && sentIds.has(holder.id) && !rejected.has(holder.id)) {
        swaps = true;
      } else {
        rejected.set(holder.wanted_by, { reason: 'taken', holder: holder.id });
      }
    }
  } while (rejected.size > refused);
  const accepted = records.filter((record) => !rejected.has(record.id));
  const result = {
    versions: {},
    rejected: [...rejected].map(([id, why]) => ({ id, ...why })),
  };
  if (accepted.length === 0) return result;

  const json = JSON.stringify(accepted);
  const statements = [
    db
      .prepare('UPDATE state SET version = version + ?, last_number = max(last_number, ?)')
      .bind(accepted.length, Number.isInteger(lastNumber) ? lastNumber : 0),
  ];
  if (swaps) {
    statements.push(
      db
        .prepare(
          'UPDATE record SET code = NULL WHERE id IN ' +
            "(SELECT json_extract(value, '$.id') FROM json_each(?))",
        )
        .bind(json),
    );
  }
  // If another device got in between, the version becomes null, or a number is
  // no longer unique. Either undoes the whole batch.
  statements.push(
    db
      .prepare(
        'INSERT INTO record (id, kind, version, base, deleted, number, code, data) ' +
          "SELECT json_extract(value, '$.id'), json_extract(value, '$.kind'), " +
          '(SELECT version FROM state) - ? + key + 1, ' +
          "json_extract(value, '$.base'), json_extract(value, '$.deleted'), " +
          "json_extract(value, '$.number'), json_extract(value, '$.code'), " +
          "json_extract(value, '$.data') FROM json_each(?) WHERE true " +
          'ON CONFLICT (id) DO UPDATE SET ' +
          'version = CASE WHEN record.version = excluded.base THEN excluded.version END, ' +
          'base = excluded.base, deleted = excluded.deleted, number = excluded.number, ' +
          'code = excluded.code, data = excluded.data ' +
          'RETURNING id, version',
      )
      .bind(accepted.length, json),
  );
  try {
    const results = await db.batch(statements);
    for (const row of results.at(-1).results) result.versions[row.id] = row.version;
  } catch (error) {
    if (!/constraint/i.test(String(error?.message))) throw error;
    throw new Refusal(409, 'busy', 'Another device was syncing at the same moment.');
  }
  return result;
}

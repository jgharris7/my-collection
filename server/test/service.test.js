import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { openDatabase } from '../src/local.js';
import { createCode, handle, PAGE } from '../src/service.js';

let db;
beforeEach(() => {
  db = openDatabase();
});

async function call(method, path, { key, body, protocol = 1 } = {}) {
  const response = await handle(
    new Request(`http://sync${path}`, {
      method,
      headers: { 'x-protocol': `${protocol}`, ...(key && { authorization: `Bearer ${key}` }) },
      body: body && (typeof body === 'string' ? body : JSON.stringify(body)),
    }),
    db,
  );
  return { status: response.status, ...(await response.json()) };
}

const pair = async (name = 'PC') =>
  call('POST', '/v1/pair', { body: { code: (await createCode(db)).code, name } });

const record = (id, more = {}) => ({
  id, kind: 'specimen', base: 0, deleted: 0, number: null, code: null, data: '{}', ...more,
});
const push = (key, records, lastNumber) =>
  call('POST', '/v1/changes', { key, body: { records, lastNumber } });
const pull = (key, after = 0) => call('GET', `/v1/changes?after=${after}`, { key });

test('an unpaired device gets nothing', async () => {
  for (const key of [undefined, 'guess']) {
    for (const [method, path] of [
      ['GET', '/v1/changes?after=0'], ['POST', '/v1/changes'], ['POST', '/v1/codes'],
      ['POST', '/v1/start'], ['GET', '/v1/devices'], ['DELETE', '/v1/devices/x'],
    ]) {
      const body = method === 'POST' ? {} : undefined;
      assert.equal((await call(method, path, { key, body })).status, 401, `${method} ${path}`);
    }
  }
});

test('a pairing code works once, however it is typed, and expires', async () => {
  const { code } = await createCode(db);
  assert.match(code, /^[A-Z2-9]{4}-[A-Z2-9]{4}$/);
  const typed = ` ${code.toLowerCase().replace('-', ' ')} `;
  assert.equal((await call('POST', '/v1/pair', { body: { code: typed } })).status, 200);
  assert.equal((await call('POST', '/v1/pair', { body: { code } })).error, 'code');
  assert.equal((await call('POST', '/v1/pair', { body: {} })).error, 'code');

  const old = (await createCode(db)).code;
  await db.prepare('UPDATE pairing SET expires = 1').all();
  assert.equal((await call('POST', '/v1/pair', { body: { code: old } })).error, 'code');
});

test('keys are not stored', async () => {
  const { key } = await pair();
  const [row] = (await db.prepare('SELECT * FROM device').all()).results;
  assert.ok(key.length >= 64 && !JSON.stringify(row).includes(key));
});

test('a paired device can add and cancel others', async () => {
  const pc = await pair('PC');
  const { code } = await call('POST', '/v1/codes', { key: pc.key });
  const phone = await call('POST', '/v1/pair', { body: { code, name: 'Phone' } });
  assert.equal(phone.collection, pc.collection);
  const { devices } = await call('GET', '/v1/devices', { key: pc.key });
  assert.deepEqual(devices.map((d) => [d.name, d.current]).sort(), [['PC', true], ['Phone', false]]);
  await call('DELETE', `/v1/devices/${phone.device}`, { key: pc.key });
  assert.equal((await pull(phone.key)).status, 401);
  assert.equal((await pull(pc.key)).status, 200);
});

test('only one device can upload the first collection', async () => {
  const a = await pair();
  const b = await pair();
  assert.ok(a.empty && b.empty);
  assert.equal((await call('POST', '/v1/start', { key: a.key })).status, 200);
  assert.equal((await call('POST', '/v1/start', { key: a.key })).status, 200);
  assert.equal((await call('POST', '/v1/start', { key: b.key })).error, 'started');
  assert.equal((await pair()).empty, false);
});

test('changes reach another device once', async () => {
  const { key } = await pair();
  const { versions } = await push(key, [record('a', { data: '{"Name":"Calcite"}' }), record('b')], 7);
  assert.deepEqual(versions, { a: 1, b: 2 });
  const first = await pull(key);
  assert.deepEqual(first.records.map((r) => r.id), ['a', 'b']);
  assert.equal(first.records[0].data, '{"Name":"Calcite"}');
  assert.equal(first.lastNumber, 7);
  assert.deepEqual((await pull(key, first.version)).records, []);
  await push(key, [record('a', { base: 1, deleted: 1 })]);
  const next = await pull(key, first.version);
  assert.deepEqual(next.records.map((r) => [r.id, r.deleted]), [['a', 1]]);
});

test('a change to an old version is refused and changes nothing', async () => {
  const { key } = await pair();
  await push(key, [record('a', { data: '1' })]);
  await push(key, [record('a', { base: 1, data: '2' })]);
  const late = await push(key, [record('a', { base: 1, data: '3' }), record('b')]);
  assert.deepEqual(late.rejected, [{ id: 'a', reason: 'stale' }]);
  assert.deepEqual(Object.keys(late.versions), ['b']);
  assert.equal((await pull(key)).records.find((r) => r.id === 'a').data, '2');
});

test('numbers are given out once, also after deleting', async () => {
  const { key } = await pair();
  await push(key, [record('a', { number: 1, code: 'x' })]);
  assert.deepEqual((await push(key, [record('b', { number: 1 })])).rejected, [
    { id: 'b', reason: 'taken', holder: 'a' },
  ]);
  assert.deepEqual((await push(key, [record('b', { number: 2, code: 'x' })])).rejected, [
    { id: 'b', reason: 'taken', holder: 'a' },
  ]);
  await push(key, [record('a', { base: 1, deleted: 1, number: 1 })]);
  assert.equal((await push(key, [record('b', { number: 1 })])).rejected.length, 1);
  assert.equal((await push(key, [record('b', { number: 2, code: 'x' })])).rejected.length, 0);
});

test('two specimens can exchange specimen numbers', async () => {
  const { key } = await pair();
  await push(key, [record('a', { number: 1, code: 'x' }), record('b', { number: 2, code: 'y' })]);
  const swapped = await push(key, [
    record('a', { base: 1, number: 1, code: 'y' }), record('b', { base: 2, number: 2, code: 'x' }),
  ]);
  assert.deepEqual(swapped.rejected, []);
});

test('two changes at the same moment: one wins, the other is told', async () => {
  const { key } = await pair();
  await push(key, [record('a')]);
  for (let round = 0; round < 20; round++) {
    const base = (await pull(key)).version;
    const answers = await Promise.all(
      ['1', '2', '3'].map((data) => push(key, [record('a', { base, data })])),
    );
    const winners = answers.filter((a) => a.versions?.a);
    assert.equal(winners.length, 1);
    for (const other of answers.filter((a) => !winners.includes(a))) {
      assert.ok(other.error === 'busy' || other.rejected[0].reason === 'stale');
    }
  }
});

test('many changes come in pages, without gaps', async () => {
  const { key } = await pair();
  for (let i = 0; i < 5; i++) {
    await push(key, Array.from({ length: 220 }, (_, n) => record(`${i}-${n}`)));
  }
  const ids = new Set();
  let after = 0;
  let page;
  do {
    page = await pull(key, after);
    assert.ok(page.records.length <= PAGE);
    page.records.forEach((r) => ids.add(r.id));
    after = page.version;
  } while (page.more);
  assert.equal(ids.size, 1100);
});

test('other versions of the app and nonsense are refused', async () => {
  const { key } = await pair();
  assert.equal((await call('GET', '/v1/changes?after=0', { key, protocol: 0 })).error, 'protocol');
  for (const body of ['nonsense', {}, { records: [] }, { records: [{ id: 'a' }] },
    { records: [record('a'), record('a')] }]) {
    assert.equal((await call('POST', '/v1/changes', { key, body })).status, 400);
  }
  assert.equal((await call('GET', '/v1/changes?after=x', { key })).status, 400);
  assert.equal((await call('GET', '/v1/elsewhere', { key })).status, 404);
  assert.equal((await pull(key, 99)).behind, true);
});

test('a chain of exchanges is stored whole or not at all', async () => {
  const { key } = await pair();
  await push(key, ['a', 'b', 'c', 'd'].map((id, i) => record(id, { number: i + 1, code: id })));
  // a wants b's, b wants c's, c wants d's, which stays.
  const chain = [['a', 1, 'b'], ['b', 2, 'c'], ['c', 3, 'd']].map(([id, n, code]) =>
    record(id, { base: n, number: n, code }));
  const refused = await push(key, chain);
  assert.deepEqual(refused.versions, {});
  assert.deepEqual(refused.rejected.map((r) => r.holder).sort(), ['b', 'c', 'd']);
  const all = await push(key, [...chain, record('d', { base: 4, number: 4, code: 'a' })]);
  assert.equal(Object.keys(all.versions).length, 4);
});

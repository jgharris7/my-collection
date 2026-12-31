// Makes the first pairing code of the online service, which no device can do
// yet. Only a hash of the code goes to the database.
//
//     npm run code            (add `-- --local` for the one on this computer)
import { spawnSync } from 'node:child_process';
import { hash, newCode, normalCode } from './service.js';

const where = process.argv.includes('--local') ? '--local' : '--remote';
const code = newCode();
const expires = Math.floor(Date.now() / 1000) + 10 * 60;
const sql =
  `INSERT INTO pairing (code_hash, expires) VALUES ('${await hash(normalCode(code))}', ${expires})`;
const { status } = spawnSync(
  process.execPath,
  ['node_modules/wrangler/bin/wrangler.js', 'd1', 'execute', 'my-collection-sync', where, '--yes',
    '--command', sql],
  { stdio: ['inherit', 'ignore', 'inherit'] },
);
if (status !== 0) process.exit(status ?? 1);
console.log(`\nPairing code: ${code}\nIt works once, for 10 minutes.`);

import { readFile } from 'node:fs/promises';
import { neon } from '@neondatabase/serverless';

const connection = process.env.GULKEY_DATABASE_ADMIN_URL;
if (!connection) throw new Error('A direct GulKey database URL is required');
const sql = neon(connection);
const migration = await readFile(new URL('./001_translation_feedback.sql', import.meta.url), 'utf8');
await sql.transaction(migration.split(';').map(command => command.trim()).filter(Boolean).map(command => sql.query(command)));

const runtime = process.env.GULKEY_DATABASE_RUNTIME_PASSWORD;
if (runtime) {
  if (!/^[a-f0-9]{64}$/.test(runtime)) throw new Error('Invalid runtime password format');
  const [exists] = await sql`SELECT 1 FROM pg_roles WHERE rolname = 'gulkey_runtime'`;
  if (exists) throw new Error('The runtime role already exists; retain its deployed credential');
  await sql.transaction([
    sql.query("CREATE ROLE gulkey_runtime LOGIN PASSWORD '" + runtime + "'"),
    sql.query("GRANT USAGE ON SCHEMA public TO gulkey_runtime"),
    sql.query("GRANT SELECT, INSERT, UPDATE ON translation_feedback TO gulkey_runtime"),
  ]);
}
console.log('GulKey feedback schema ready.');
